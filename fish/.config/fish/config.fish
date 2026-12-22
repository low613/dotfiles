if status is-interactive
    # No welcome message
    set -g fish_greeting

    fzf --fish | source
    zoxide init fish | source
    # Commands to run in interactive sessions can go here
end
