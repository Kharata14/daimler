# Daimler: when a terminal command takes 10 s or more and you've switched away from that
# terminal, the island tells you it finished (or failed). Remove this file to turn it off.
function __daimler_cmd_done --on-event fish_postexec
    set -l st $status
    test -n "$CMD_DURATION"; and test "$CMD_DURATION" -ge 10000; or return
    set -l prog (string split -f1 ' ' -- (string trim -- $argv[1]))
    contains -- $prog nvim vim vi nano micro hx less more man htop btop top ssh mosh claude tmux zellij python python3 ipython node fish bash zsh sudoedit yazi ranger lazygit; and return
    command -q qs; or return
    # still looking at this terminal? then you already saw it
    set -l win (hyprctl -j activewindow 2>/dev/null | string match -rg '"pid": (\d+)')
    set -l p $fish_pid
    while test -n "$p"; and test "$p" -gt 1
        test "$p" = "$win"; and return
        set p (string trim -- (ps -o ppid= -p $p 2>/dev/null))
    end
    qs -c daimler ipc call activity command (string sub -l 120 -- $argv[1]) $CMD_DURATION $st >/dev/null 2>&1 &
    disown 2>/dev/null
end
