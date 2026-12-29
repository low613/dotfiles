function autossh --description "autossh with a TERM that remote hosts know"
    # Ghostty's shell integration wraps `ssh` to do this, but autossh runs the
    # ssh binary itself, so xterm-ghostty would reach hosts without its terminfo.
    if test "$TERM" = xterm-ghostty
        TERM=xterm-256color command autossh $argv
    else
        command autossh $argv
    end
end
