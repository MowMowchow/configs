
# >>> conda initialize >>>
# !! Contents within this block are managed by 'conda init' !!
if test -f /Users/jhou/anaconda3/bin/conda
    eval /Users/jhou/anaconda3/bin/conda "shell.fish" "hook" $argv | source
end
# <<< conda initialize <<<



if test -d "$HOME/.local/bin"
    fish_add_path "$HOME/.local/bin"
end
