
# Homebrew (macOS): before asdf, whose shims must win
for _brew in /opt/homebrew/bin/brew /usr/local/bin/brew
    if test -x $_brew
        $_brew shellenv fish | source
        break
    end
end
set --erase _brew

# ASDF configuration code
if test -z $ASDF_DATA_DIR
    set _asdf_shims "$HOME/.asdf/shims"
else
    set _asdf_shims "$ASDF_DATA_DIR/shims"
end

# Do not use fish_add_path (added in Fish 3.2) because it
# potentially changes the order of items in PATH
if not contains $_asdf_shims $PATH
    set -gx --prepend PATH $_asdf_shims
end
set --erase _asdf_shims

# npmrc outside ~/.npmrc: nvm (used by some AUR PKGBUILDs) aborts if ~/.npmrc
# has `prefix`, and ours sends `npm i -g` to ~/.local.
set -gx NPM_CONFIG_USERCONFIG "$HOME/.config/npm/npmrc"

# Prompt, starship, aliases, etc.

function fish_prompt -d "Write out the prompt"
    # This shows up as USER@HOST /home/user/ >, with the directory colored
    # $USER and $hostname are set by fish, so you can just use them
    # instead of using `whoami` and `hostname`
    printf '%s@%s %s%s%s > ' $USER $hostname \
        (set_color $fish_color_cwd) (prompt_pwd) (set_color normal)
end

# Commands to run in interactive sessions can go here
if status is-interactive
    # Path
    set -gx PATH $HOME/.local/bin $PATH

    # Tools
    bash ~/.config/fastfetch/random.sh
    atuin init fish | source

    # No greeting
    set fish_greeting

    # Use starship
    function starship_transient_prompt_func
        starship module character
    end
    if test "$TERM" != "linux" && command -q starship
        starship init fish | source
        enable_transience
    end

    # Colors
    if test -f ~/.local/state/quickshell/user/generated/terminal/sequences.txt
        cat ~/.local/state/quickshell/user/generated/terminal/sequences.txt
    end

    # Aliases
    # kitty doesn't clear properly so we need to do this weird printing
    alias clear "printf '\033[2J\033[3J\033[1;1H'"
    alias celar "printf '\033[2J\033[3J\033[1;1H'"
    alias claer "printf '\033[2J\033[3J\033[1;1H'"
    if test (uname) = Linux
        alias pamcan pacman
        # The Arch package installs Zed as `zeditor` (`zed` clashes with another binary)
        alias zed zeditor
    end
    if test "$TERM" != "linux"
        alias ls 'eza --icons'
    end
    if test "$TERM" = "xterm-kitty"
        alias ssh 'kitten ssh'
    end
end
