function zj --description 'Start zellij without COLORTERM for Codex TUI colors'
    env -u COLORTERM zellij $argv
end
