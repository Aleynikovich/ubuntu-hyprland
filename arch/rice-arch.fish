# Arch's names for what templates/fish-rice.fish sets up on Ubuntu (there: `batcat`, and fzf's bindings under /usr/share/doc)
status is-interactive; or return
if command -q fzf
    fzf --fish | source
    set -gx FZF_DEFAULT_OPTS "--height 40% --layout=reverse --border rounded --info=inline --color=bg+:#363a4f,bg:-1,spinner:#f4dbd6,hl:#ed8796,fg:#cad3f5,header:#ed8796,info:#c6a0f6,pointer:#f4dbd6,marker:#b7bdf8,fg+:#cad3f5,prompt:#c6a0f6,hl+:#ed8796"
end
if command -q bat
    alias cat 'bat --paging=never --style=plain'
    set -gx BAT_THEME "Catppuccin Macchiato"
    set -gx MANPAGER "sh -c 'col -bx | bat -l man -p'"
end
