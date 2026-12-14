# 1PASSWORD
export SSH_AUTH_SOCK="$HOME/.ssh/agent.sock"

# ANDROID
# export ANDROID_HOME="$HOME/dev/android/sdk"
# export MANPATH="/usr/local/man:$MANPATH"
# export PATH="$PATH:$ANDROID_HOME/tools"
# export PATH="$PATH:$ANDROID_HOME/platform-tools"

# ANSIBLE
export ANSIBLE_CONFIG="$XDG_CONFIG_HOME/ansible/ansible.cfg"

# DIRENV
if (( $+commands[direnv] )); then
  eval "$(direnv hook zsh)"
fi

# ELIXIR
export MIX_XDG=1 # https://hexdocs.pm/hex/Mix.Tasks.Hex.Config.html

# FLY
export FLY_CONFIG_DIR="$XDG_CONFIG_HOME/fly"

# FZF
# [ -f ${XDG_CONFIG_HOME}/fzf/fzf.zsh ] && source ${XDG_CONFIG_HOME}/fzf/fzf.zsh
if (( $+commands[fzf] )); then
  source <(fzf --zsh)
fi

# GOLANG
export GOPATH="$HOME/dev/go"
case "$(uname -s)" in
  Darwin)
    export GOROOT="$(brew --prefix golang)/libexec"
    ;;
  # Linux)
  #   export GOROOT="/usr/lib/go"
  #   ;;
esac
export GOBIN="$GOPATH/bin"
if (( $+commands[go] )); then
  export PATH="$PATH:$(go env GOPATH)/bin"
fi

case "$(uname -s)" in
  Darwin)
    # GNUSED
    export PATH="$(brew --prefix gsed)/libexec/gnubin:$PATH"
  ;;
esac

# GPG
export GPG_TTY=$(tty)

# LAZYGIT
export LG_CONFIG_FILE="$XDG_CONFIG_HOME/lazygit/config.yml,$XDG_CONFIG_HOME/lazygit/themes/mocha/teal.yml"

# LESS
# Add syntax highlighting to less
if (( $+commands[bat] )); then
  export LESSOPEN="| bat --paging=never --color=always %s"
fi

# MAILPIT
export MP_DATABASE="$XDG_STATE_HOME/mailpit/database.db"

# # NGROK (I know, I know)
# if command -v ngrok &>/dev/null; then
#   eval "$(ngrok completion)"
# fi

# POSTGRES
case "$(uname -s)" in
  Darwin)
    export PATH="$PATH:/Applications/Postgres.app/Contents/Versions/latest/bin"
  ;;
esac
export PGRX_HOME="$XDG_DATA_HOME/pgrx"

# PNPM
export PNPM_HOME='/home/seven/.local/share/pnpm'
case ":$PATH:" in
  ":$PNPM_HOME/bin:"*) ;;
  *) export PATH="$PNPM_HOME/bin:$PATH" ;;
esac

# # RESTERM
# export RESTERM_CONFIG_DIR="$XDG_CONFIG_HOME/resterm"

# RUST
if [[ "$OSTYPE" == darwin* ]] && (( $+commands[brew] )); then
  if rustup_prefix="$(brew --prefix rustup 2>/dev/null)"; then
    path=("$rustup_prefix/bin" $path)
  fi
  unset rustup_prefix
fi

# STARSHIP
export STARSHIP_CONFIG="$XDG_CONFIG_HOME/starship/starship.toml"
if (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi

# STOW
export STOW_DIR="$HOME/.dotfiles"

# TMUX
export ZSH_TMUX_CONFIG="$XDG_CONFIG_HOME/tmux/tmux.conf"  # For the zplug plugin
# tmux attach -t completion
_tmux_attach_completion() {
  # Check if the current command is 'tmux attach'
  if [[ "$words[1]" == "tmux" && "$words[2]" == "attach" ]]; then
    # Define the expected options and arguments
    _arguments \
      '-t+[Specify tmux session]:session name:(_tmux_list_sessions)' \
      '*: :_files'
  else
    # Fallback to default completion
    _arguments '*:filename:_files'
  fi
}
# Helper function to list tmux sessions
_tmux_list_sessions() {
  local -a sessions
  # Fetch the list of tmux sessions, handling cases with no sessions
  sessions=("${(@f)$(tmux list-sessions -F '#S' 2>/dev/null)}")
  if (( ${#sessions} )); then
    _describe 'tmux session' sessions
  else
    _message 'No active tmux sessions'
  fi
}
# Associate the completion function with 'tmux attach'
compdef _tmux_attach_completion tmux


# ZOXIDE
if (( $+commands[zoxide] )); then
  eval "$(zoxide init zsh)"
fi
