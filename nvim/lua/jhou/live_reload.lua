-- Live-reload for buffers modified externally (e.g., by coding agents, git, or
-- formatters) with zero external plugins and O(open dirs) watch usage so huge
-- repos (millions of files in target/var/reports) incur zero scanning overhead.
--
-- Design:
--   1. Watch only the immediate parent directories (non-recursive) of loaded,
--      normal file buffers via libuv (`vim.uv.new_fs_event`), deduplicated and
--      ref-counted per directory and capped well below Linux's default
--      `fs.inotify.max_user_instances = 128`.
--   2. Watching parent directories (rather than file inodes) survives atomic
--      temp-file + rename() writes used by coding agents and editors.
--   3. Ignore sibling-file churn in O(1) inside the libuv callback before ever
--      scheduling into Neovim's main loop, and coalesce bursts per buffer with
--      a 100ms debounce timer.
--   4. Suppress self-writes (`:w` / format-on-save) and defer reloads while in
--      cmdline, completion popup, or insert mode on the target buffer.
--   5. Handle dirty-buffer conflicts via `FileChangedShell` without blocking
--      `W11` modal prompts, plus `:DiffDisk` (`<leader>dr`) for side-by-side
--      comparison against the on-disk file.

local M = {}

local DEBOUNCE_MS = 100
local SELF_WRITE_GRACE_NS = 250 * 1e6
local MAX_WATCHED_DIRS = 64

-- dir -> { handle = uv_fs_event_t, bufs = { [bufnr] = basename }, files = { [basename] = { [bufnr] = true } }, last_used = hrtime }
local dir_watchers = {}
local watched_dir_count = 0

-- bufnr -> { dir = string, basename = string }
local buf_watch = {}

-- bufnr -> uv_timer_t
local debounce_timers = {}

-- bufnr -> true (deferred until safe mode)
local pending_reloads = {}

-- bufnr -> monotonic_ns until which fs events are treated as our own :w
local ignore_until = {}

-- bufnr -> last disk mtime_sec:mtime_nsec notified as a dirty conflict
local last_conflict_stamp = {}

-- Metrics for inspection/tests
local stats = {
  checktimes = 0,
  reloads = 0,
  conflicts = 0,
  ignored_sibling_events = 0,
}

local function normalize_path(path)
  if not path or path == "" then
    return nil
  end
  local abs = vim.fn.fnamemodify(path, ":p")
  return vim.fs.normalize(vim.uv.fs_realpath(abs) or abs)
end

local function is_watchable_buf(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) or not vim.api.nvim_buf_is_loaded(bufnr) then
    return false
  end
  if vim.bo[bufnr].buftype ~= "" then
    return false
  end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" or name:match("^[%w+.-]+://") then
    return false
  end
  return true
end

local function close_handle(h)
  if not h then
    return
  end
  pcall(function()
    if not h:is_closing() then
      h:stop()
      h:close()
    end
  end)
end

local function stop_timer(bufnr)
  local t = debounce_timers[bufnr]
  if t then
    debounce_timers[bufnr] = nil
    close_handle(t)
  end
end

local function is_safe_to_check(bufnr)
  if vim.fn.getcmdwintype() ~= "" or vim.fn.pumvisible() == 1 then
    return false
  end
  local mode = vim.api.nvim_get_mode().mode
  local prefix = mode:sub(1, 1)
  -- Block during command-line, ex, replace, select, prompt, operator-pending
  if prefix == "c" or prefix == "r" or prefix == "s" or prefix == "S" or prefix == "!" or mode:find("^no") then
    return false
  end
  -- Allow live-reloading *other* visible splits while typing in Insert mode,
  -- but defer reloading the buffer the user is actively typing into.
  if prefix == "i" and vim.api.nvim_get_current_buf() == bufnr then
    return false
  end
  return true
end

local function run_checktime(bufnr)
  if not is_watchable_buf(bufnr) then
    pending_reloads[bufnr] = nil
    return
  end
  local until_ns = ignore_until[bufnr]
  if until_ns and vim.uv.hrtime() < until_ns then
    return
  end
  if not is_safe_to_check(bufnr) then
    pending_reloads[bufnr] = true
    return
  end
  pending_reloads[bufnr] = nil
  stats.checktimes = stats.checktimes + 1
  -- Buffer-scoped checktime avoids stat'ing every open buffer on every event.
  pcall(vim.cmd, ("silent! checktime %d"):format(bufnr))
end

local function schedule_check(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  local until_ns = ignore_until[bufnr]
  if until_ns and vim.uv.hrtime() < until_ns then
    return
  end
  local timer = debounce_timers[bufnr]
  if not timer then
    timer = vim.uv.new_timer()
    if not timer then
      return
    end
    debounce_timers[bufnr] = timer
  end
  timer:stop()
  timer:start(
    DEBOUNCE_MS,
    0,
    vim.schedule_wrap(function()
      stop_timer(bufnr)
      run_checktime(bufnr)
    end)
  )
end

local function remove_dir_watcher(dir)
  local entry = dir_watchers[dir]
  if not entry then
    return
  end
  close_handle(entry.handle)
  dir_watchers[dir] = nil
  watched_dir_count = math.max(0, watched_dir_count - 1)
  for b in pairs(entry.bufs) do
    if buf_watch[b] and buf_watch[b].dir == dir then
      buf_watch[b] = nil
    end
  end
end

local function evict_lru_dir(protected_dir)
  -- Prefer evicting a directory with no visible windows, oldest last_used first.
  local visible_bufs = {}
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    visible_bufs[vim.api.nvim_win_get_buf(win)] = true
  end

  local victim, victim_visible, victim_ts = nil, true, math.huge
  for dir, entry in pairs(dir_watchers) do
    if dir ~= protected_dir then
      local has_vis = false
      for b in pairs(entry.bufs) do
        if visible_bufs[b] then
          has_vis = true
          break
        end
      end
      if (victim_visible and not has_vis) or (has_vis == victim_visible and entry.last_used < victim_ts) then
        victim = dir
        victim_visible = has_vis
        victim_ts = entry.last_used
      end
    end
  end

  if victim then
    remove_dir_watcher(victim)
  end
end

local function ensure_dir_watcher(dir)
  local existing = dir_watchers[dir]
  if existing then
    existing.last_used = vim.uv.hrtime()
    return existing
  end

  local st = vim.uv.fs_stat(dir)
  if not st or st.type ~= "directory" then
    return nil
  end

  if watched_dir_count >= MAX_WATCHED_DIRS then
    evict_lru_dir(dir)
  end

  local handle = vim.uv.new_fs_event()
  if not handle then
    return nil
  end

  local entry = {
    handle = handle,
    bufs = {},
    files = {},
    last_used = vim.uv.hrtime(),
  }

  local ok = pcall(function()
    assert(handle:start(dir, { recursive = false }, function(err, filename)
      if err then
        vim.schedule(function()
          remove_dir_watcher(dir)
        end)
        return
      end

      -- O(1) sibling filter: ignore unrelated files in busy directories before
      -- touching Neovim's main loop.
      if filename and filename ~= "" then
        local targets = entry.files[filename]
        if not targets then
          stats.ignored_sibling_events = stats.ignored_sibling_events + 1
          return
        end
        local now = vim.uv.hrtime()
        for bufnr in pairs(targets) do
          local until_ns = ignore_until[bufnr]
          if not until_ns or now >= until_ns then
            vim.schedule(function()
              schedule_check(bufnr)
            end)
          end
        end
      else
        -- Filename unavailable (platform edge case): check all watched buffers in dir.
        local now = vim.uv.hrtime()
        for bufnr in pairs(entry.bufs) do
          local until_ns = ignore_until[bufnr]
          if not until_ns or now >= until_ns then
            vim.schedule(function()
              schedule_check(bufnr)
            end)
          end
        end
      end
    end))
  end)

  if not ok then
    close_handle(handle)
    return nil
  end

  dir_watchers[dir] = entry
  watched_dir_count = watched_dir_count + 1
  return entry
end

local function unwatch_buf(bufnr)
  stop_timer(bufnr)
  pending_reloads[bufnr] = nil
  ignore_until[bufnr] = nil
  last_conflict_stamp[bufnr] = nil

  local info = buf_watch[bufnr]
  if not info then
    return
  end
  buf_watch[bufnr] = nil

  local entry = dir_watchers[info.dir]
  if not entry then
    return
  end
  entry.bufs[bufnr] = nil
  local fset = entry.files[info.basename]
  if fset then
    fset[bufnr] = nil
    if next(fset) == nil then
      entry.files[info.basename] = nil
    end
  end
  if next(entry.bufs) == nil then
    remove_dir_watcher(info.dir)
  end
end

local function watch_buf(bufnr)
  if not is_watchable_buf(bufnr) then
    unwatch_buf(bufnr)
    return
  end
  local path = normalize_path(vim.api.nvim_buf_get_name(bufnr))
  if not path then
    unwatch_buf(bufnr)
    return
  end
  local dir = vim.fs.dirname(path)
  local basename = vim.fs.basename(path)
  if not dir or dir == "" or not basename or basename == "" then
    unwatch_buf(bufnr)
    return
  end

  local prev = buf_watch[bufnr]
  if prev and prev.dir == dir and prev.basename == basename and dir_watchers[dir] then
    dir_watchers[dir].last_used = vim.uv.hrtime()
    return
  end
  if prev then
    unwatch_buf(bufnr)
  end

  local entry = ensure_dir_watcher(dir)
  if not entry then
    return
  end
  entry.bufs[bufnr] = basename
  entry.files[basename] = entry.files[basename] or {}
  entry.files[basename][bufnr] = true
  buf_watch[bufnr] = { dir = dir, basename = basename }
end

local function flush_pending()
  for bufnr in pairs(pending_reloads) do
    run_checktime(bufnr)
  end
end

--- Side-by-side diff of the current buffer against the current file on disk.
function M.diff_with_disk()
  local bufnr = vim.api.nvim_get_current_buf()
  local path = vim.api.nvim_buf_get_name(bufnr)
  if path == "" or vim.fn.filereadable(path) ~= 1 then
    vim.notify("No readable file on disk for current buffer.", vim.log.levels.WARN)
    return
  end
  local ft = vim.bo[bufnr].filetype
  local disk_lines = vim.fn.readfile(path)

  vim.cmd("diffthis")
  vim.cmd("vnew")
  local scratch = vim.api.nvim_get_current_buf()
  vim.bo[scratch].buftype = "nofile"
  vim.bo[scratch].bufhidden = "wipe"
  vim.bo[scratch].swapfile = false
  vim.bo[scratch].filetype = ft
  vim.api.nvim_buf_set_lines(scratch, 0, -1, false, disk_lines)
  vim.bo[scratch].modifiable = false
  pcall(vim.api.nvim_buf_set_name, scratch, "[Disk] " .. vim.fn.fnamemodify(path, ":t"))
  vim.cmd("diffthis")

  vim.keymap.set("n", "q", function()
    if vim.api.nvim_buf_is_valid(scratch) then
      vim.api.nvim_buf_delete(scratch, { force = true })
    end
    vim.cmd("diffoff!")
  end, { buffer = scratch, desc = "Close disk diff" })
end

function M._stats()
  return {
    watched_dirs = watched_dir_count,
    watched_bufs = vim.tbl_count(buf_watch),
    checktimes = stats.checktimes,
    reloads = stats.reloads,
    conflicts = stats.conflicts,
    ignored_sibling_events = stats.ignored_sibling_events,
    max_watched_dirs = MAX_WATCHED_DIRS,
  }
end

function M._reset_stats()
  stats.checktimes = 0
  stats.reloads = 0
  stats.conflicts = 0
  stats.ignored_sibling_events = 0
end

local initialized = false

function M.setup()
  if initialized then
    return
  end
  initialized = true

  local group = vim.api.nvim_create_augroup("jhou-live-reload", { clear = true })

  -- Attach directory watchers as real file buffers are loaded/entered/renamed.
  vim.api.nvim_create_autocmd({ "BufReadPost", "BufEnter", "BufFilePost" }, {
    group = group,
    desc = "Watch parent directory of loaded file buffer for external edits",
    callback = function(args)
      watch_buf(args.buf)
    end,
  })

  -- Release watchers cleanly when buffers are closed/unloaded or Neovim exits.
  vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout", "BufUnload" }, {
    group = group,
    desc = "Release directory watcher when buffer is closed",
    callback = function(args)
      unwatch_buf(args.buf)
    end,
  })

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    desc = "Close all live-reload libuv handles on exit",
    callback = function()
      for bufnr in pairs(debounce_timers) do
        stop_timer(bufnr)
      end
      for dir in pairs(dir_watchers) do
        remove_dir_watcher(dir)
      end
    end,
  })

  -- Suppress self-triggered fs events from our own :w / format-on-save.
  vim.api.nvim_create_autocmd("BufWritePre", {
    group = group,
    callback = function(args)
      ignore_until[args.buf] = vim.uv.hrtime() + 10 * 1e9 -- extended during write
    end,
  })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(args)
      ignore_until[args.buf] = vim.uv.hrtime() + SELF_WRITE_GRACE_NS
      last_conflict_stamp[args.buf] = nil
      watch_buf(args.buf)
    end,
  })

  -- Flush any reloads deferred during insert/cmdline/completion.
  vim.api.nvim_create_autocmd({ "InsertLeave", "CmdlineLeave", "ModeChanged" }, {
    group = group,
    callback = function()
      if next(pending_reloads) ~= nil then
        flush_pending()
      end
    end,
  })

  -- Lightweight fallback for network mounts (NFS/SSHFS) or when watch cap is hit.
  vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter" }, {
    group = group,
    desc = "Fallback checktime on focus/buffer switch",
    callback = function(args)
      if next(pending_reloads) ~= nil then
        flush_pending()
      end
      if is_watchable_buf(args.buf) then
        run_checktime(args.buf)
      end
    end,
  })

  -- Suppress blocking W11 modal prompts; reload clean buffers seamlessly and
  -- protect unsaved local edits with a throttled non-blocking notice.
  vim.api.nvim_create_autocmd("FileChangedShell", {
    group = group,
    desc = "Handle external file changes without blocking modal prompts",
    callback = function(args)
      local bufnr = args.buf
      local reason = vim.v.fcs_reason
      local short = vim.fn.fnamemodify(args.match, ":t")

      if reason == "deleted" then
        vim.v.fcs_choice = ""
        vim.schedule(function()
          vim.notify(
            ("%s was deleted on disk (buffer kept open)."):format(short),
            vim.log.levels.WARN
          )
        end)
        return
      end

      if vim.bo[bufnr].modified then
        -- Keep unsaved user edits safely without blocking W11 prompt.
        vim.v.fcs_choice = ""
        stats.conflicts = stats.conflicts + 1
        local st = vim.uv.fs_stat(args.match)
        local stamp = st and (st.mtime.sec .. ":" .. st.mtime.nsec) or tostring(vim.uv.hrtime())
        if last_conflict_stamp[bufnr] ~= stamp then
          last_conflict_stamp[bufnr] = stamp
          vim.schedule(function()
            vim.notify(
              ("%s changed on disk (unsaved edits kept). <leader>dr to diff, :e! to load disk."):format(short),
              vim.log.levels.WARN
            )
          end)
        end
      else
        vim.v.fcs_choice = "reload"
      end
    end,
  })

  -- Quiet status-line echo on clean reload (never triggers hit-enter prompts).
  vim.api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    desc = "Quietly echo when a clean buffer reloads from disk",
    callback = function(args)
      if not vim.bo[args.buf].modified then
        stats.reloads = stats.reloads + 1
        local short = vim.fn.fnamemodify(args.match, ":t")
        vim.schedule(function()
          vim.api.nvim_echo({ { ("Reloaded %s (changed on disk)"):format(short), "Comment" } }, false, {})
        end)
      end
    end,
  })

  vim.api.nvim_create_user_command("DiffDisk", M.diff_with_disk, {
    desc = "Diff current buffer against its on-disk file",
  })
  vim.keymap.set("n", "<leader>dr", M.diff_with_disk, {
    desc = "Diff current buffer against disk",
  })

  -- Attach to any buffers already loaded before setup() ran.
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if is_watchable_buf(bufnr) then
      watch_buf(bufnr)
    end
  end
end

return M
