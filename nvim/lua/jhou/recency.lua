local M = {}

-- In-memory storage: { [filepath] = monotonic_ns }
M.visited = {}
M.max_entries = 50

function M.record_visit(filepath)
  -- Skip empty, terminal, VCS, and virtual-URI buffers
  if
    filepath == ""
    or filepath:match("^term://")
    or filepath:match("^fugitive://")
    or filepath:match("^minifiles://")
  then
    return
  end
  M.visited[filepath] = vim.uv.hrtime()
  M.prune()
end

function M.prune()
  -- Count first: this runs on every BufEnter, and building/sorting is wasted
  -- work in the common case of being under the cap.
  local n = 0
  for _ in pairs(M.visited) do
    n = n + 1
  end
  if n <= M.max_entries then
    return
  end

  local entries = {}
  for path, ts in pairs(M.visited) do
    table.insert(entries, { path = path, time = ts })
  end
  table.sort(entries, function(a, b)
    return a.time > b.time
  end)

  M.visited = {}
  for i = 1, M.max_entries do
    M.visited[entries[i].path] = entries[i].time
  end
end

function M.get_sorted()
  local entries = {}
  for path, ts in pairs(M.visited) do
    if vim.fn.filereadable(path) == 1 then
      table.insert(entries, { value = path, time = ts })
    end
  end
  table.sort(entries, function(a, b)
    return a.time > b.time
  end)
  return entries
end

return M
