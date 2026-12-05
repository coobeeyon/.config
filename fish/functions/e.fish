function e --description 'Open emacs on a folder as its project (default: current folder)'
    set -l dir .
    if set -q argv[1]
        set dir $argv[1]
    end
    set dir (realpath $dir)
    emacs -nw --eval "(mybuddy-project-start \"$dir\")"
end
