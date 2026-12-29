# Color Codes (RGB)
LIGHT_BLUE=$'\e[38;2;116;199;236m' #74c7ec
LIGHT_GREEN=$'\e[38;2;166;227;161m' #a6e3a1
LIGHT_YELLOW=$'\e[38;2;249;226;175m' #f9e2af
LIGHT_RED=$'\e[38;2;243;139;168m' #f38ba8
RESET_COLOR=$'\e[0m'

## @description: Prints a message in an informational color (light blue).
## @param {string} message: The message to print.
function info {
  printf "%b\n" "${LIGHT_BLUE}${1}${RESET_COLOR}"
}

## @description: Prints a message in a success color (light green).
## @param {string} message: The message to print.
function success {
  printf "%b\n" "${LIGHT_GREEN}${1}${RESET_COLOR}"
}

## @description: Prints a message in a warning color (light yellow).
## @param {string} message: The message to print.
function warning {
  printf "%b\n" "${LIGHT_YELLOW}${1}${RESET_COLOR}"
}

## @description: Prints a message in an error color (light red).
## @param {string} message: The message to print.
function error {
  printf "%b\n" "${LIGHT_RED}${1}${RESET_COLOR}"
}

## @description: Copies standard input to the active system clipboard.
function clipboard.copy {
  if (( $+commands[pbcopy] )); then
    command pbcopy
  elif (( $+commands[wl-copy] )); then
    command wl-copy
  elif (( $+commands[xclip] )); then
    command xclip -selection clipboard
  elif (( $+commands[xsel] )); then
    command xsel --clipboard --input
  else
    error "No supported clipboard command found (pbcopy, wl-copy, xclip, or xsel)."
    return 127
  fi
}

## @description: Writes the active system clipboard to standard output.
function clipboard.paste {
  if (( $+commands[pbpaste] )); then
    command pbpaste
  elif (( $+commands[wl-paste] )); then
    command wl-paste --no-newline
  elif (( $+commands[xclip] )); then
    command xclip -selection clipboard -o
  elif (( $+commands[xsel] )); then
    command xsel --clipboard --output
  else
    error "No supported clipboard command found (pbpaste, wl-paste, xclip, or xsel)."
    return 127
  fi
}

## @description: Copies the current working directory to the clipboard.
function pwdc {
  pwd | clipboard.copy
}

## @description: Generates a four-word phrase and copies it to the clipboard.
function random.phrase {
  local word_list="${RANDOM_WORDS_FILE:-}"
  local candidate
  local random_seed=$(( RANDOM * 32768 + RANDOM ))

  if [[ -z "$word_list" ]]; then
    for candidate in \
      /usr/share/dict/words \
      /usr/share/dict/american-english \
      /opt/homebrew/share/dict/words \
      /usr/local/share/dict/words
    do
      if [[ -r "$candidate" ]]; then
		word_list="$candidate"
		break
      fi
    done
  fi

  if [[ -z "$word_list" || ! -r "$word_list" ]]; then
    error "No readable word list found. Set RANDOM_WORDS_FILE to a word-list path."
    return 1
  fi

  awk -v seed="$random_seed" '
    { for (i = 1; i <= NF; i++) words[++count] = $i }
    END {
      if (count < 4) exit 1
      srand(seed)
      phrase = words[int(rand() * count) + 1]
      for (i = 2; i <= 4; i++) phrase = phrase "_" words[int(rand() * count) + 1]
      printf "%s", phrase
    }
  ' "$word_list" | clipboard.copy
}

## @description: Generates a random password and copies it to the clipboard.
function random.pwd {
  if (( ! $+commands[openssl] )); then
    error "openssl is required to generate a random password."
    return 127
  fi

  command openssl rand -hex 64 | clipboard.copy
}

## @description: Opens the configured notes directory in Neovim.
## Set NOTES_DIR to use a different directory on either platform.
function notes {
  local notes_dir="${NOTES_DIR:-}"

  if [[ -z "$notes_dir" ]]; then
    case "$(uname -s)" in
      Darwin)
		notes_dir="$HOME/Library/Mobile Documents/iCloud~md~obsidian/Documents/whyimnobody"
		;;
      Linux)
		notes_dir="${XDG_DOCUMENTS_DIR:-$HOME/Documents}/whyimnobody"
		;;
      *)
		notes_dir="$HOME/Documents/whyimnobody"
		;;
    esac
  fi

  if [[ ! -d "$notes_dir" ]]; then
    error "Notes directory does not exist: $notes_dir (set NOTES_DIR to override it)."
    return 1
  fi

  nvim "$notes_dir" "$@"
}

## @description: Launches the user-local Caelestia shell when available.
function shell {
  if (( ! $+commands[caelestia-local] )); then
    error "caelestia-local is not installed or is not on PATH."
    return 127
  fi

  command caelestia-local shell "$@"
}
## @description: Refreshes the current Zsh session.
## If background jobs are running, it prints an error message.
## Otherwise, it executes a new Zsh shell.
function refresh {
  if [ -n "$(jobs)" ]; then
    error "Error: %j job(s) in background"
  else
    exec zsh -l
  fi
}

## @description: Decodes a JWT (JSON Web Token).
## @param {string} jwt: The JWT string.
## @return {string} The decoded header and payload of the JWT (printed to stdout).
## @note: The function uses `jq` to decode and format the JWT.
function decode.jwt {
  jq -R 'split(".") | .[0] | @base64d | fromjson' <<<"$1" && jq -R 'split(".") | .[1] | @base64d | fromjson' <<<"$1"
}

## @description: Formats JSON data.
## @param {string} [filename=/tmp/some.json]: The filename to save the JSON data to. Defaults to /tmp/some.json.
## Reads JSON data from the clipboard, formats it using `jq`, and saves it to the specified file.
function format.json {
  clipboard.paste >"${1:-/tmp/some.json}" && jq . "${1:-/tmp/some.json}"
}

## @description: Serves the current directory over the tailnet on port 8765.
function serve.tailnet {
  local tailscale_ip

  if ! tailscale_ip="$(tailscale ip -4)"; then
    error "Could not get the Tailscale IPv4 address. Is Tailscale running?"
    return 1
  fi
  if [[ -z "$tailscale_ip" ]]; then
    error "Tailscale did not return an IPv4 address."
    return 1
  fi

  python3 -m http.server 8765 --bind "$tailscale_ip"
}

function upgrade {
  case "$(uname -s)" in
    Darwin)
      brew update-if-needed 
      brew upgrade
      brew cleanup
    ;;
    Linux)
      sudo pacman -Syu --noconfirm
      yay -Syu --noconfirm
    ;;
  esac
  zinit update
}

dotfiles() {
  tmux has-session -t dotfiles 2>/dev/null
  if [ $? != 0 ]; then
    tmux new-session -s dotfiles -d "nvim $HOME/.dotfiles"
  fi
  tmux attach-session -t dotfiles
}

ta()  { tmux attach -t "$@"; }
tad() { tmux attach -d -t "$@"; }
ts()  { tmux new-session -s "$@"; }
tl()  { tmux list-sessions; }
tkss() { tmux kill-session -t "$@"; }
tksv() { tmux kill-server; }
tz() {
  CONFIG_DIR="${XDG_CONFIG_HOME}/tmux" tmux-sessionizer;
}

set_terminal_title() {
    local title=""
    local current_dir=$(basename "$PWD")

    if [ -n "$TMUX" ]; then
        local current_cmd=$(tmux display-message -p '#{pane_current_command}')
        if [[ "$current_cmd" != "zsh" && "$current_cmd" != "bash" ]]; then
            title="$current_cmd | $current_dir"
        else
            title="$current_dir"
        fi
    else
        title="$current_dir"
    fi
 
    # For Ghostty with shell integration, use the proper escape sequence
    # but wrap it to work with shell integration
    if [ -n "$GHOSTTY_RESOURCES_DIR" ]; then
        # Ghostty shell integration compatible
        printf "\e]133;A\e\\"  # Start command
        printf "\e]0;%s\a" "$title"
        printf "\e]133;B\e\\"  # End command
    else
        # Fallback for when shell integration is off
        printf "\e]0;%s\a" "$title"
    fi
}
## @description: Checks and installs a package.
## @param {string} package: The name of the package to install.
## @param {string} type: The type of package ("app_store", "formula", "cask", "go", "rust").
## @return {integer} 0 on success, 1 on failure.
## @note: This function uses a database to track installed packages and skips installation if the package is already installed.
## It supports different package managers (mas, brew, go, cargo).
function install_package {
  local package="$1"
  local type="$2"
  local is_installed=0

  # Check if the package is already in the database.
  is_installed=$(sqlite3 "$PACKAGES_DATABASE" "SELECT COUNT(*) FROM packages WHERE name = '$package' AND type = '$type';")
  if (( is_installed > 0 )); then
    info "Package '$package' ($type) already installed. Skipping."
    return 0
  fi

  local install_cmd=""
  case "$type" in
    "app_store") install_cmd="mas install" ;;
    "formula") install_cmd="brew install" ;;
    "cask") install_cmd="brew install --cask" ;;
    "go") install_cmd="go install" ;;
    "rust") install_cmd="cargo install" ;;
    *) error "Invalid package type: $type" ; return 1 ;;
  esac

  info "Installing '$package' ($type)..."

  if ! $(echo "$install_cmd" "$package" ); then
    error "Error installing $type package: '$package'."
    error "Exiting."
    return 1
  fi

  # Add the newly installed package to the database.
  sqlite3 "$PACKAGES_DATABASE" "INSERT INTO packages (name, type) VALUES ('$package', '$type')"
  return 0
}

## @description: Uninstalls packages of a given type.
## @param {string} type: The type of packages to uninstall ("formula", "cask", "go", "rust", "app_store", "nix").
## @param {string} packages_array_name: The name of the array variable containing the packages to uninstall.
## @param {string} [current_packages_file]: The path to a file containing the currently installed packages of this type (used for formulae and casks).  If empty, it assumes the packages are no longer present and attempts uninstallation.
## @return {integer} 0 on success (all packages processed), 1 on error (at least one uninstall command failed).
## @note: This function iterates through the packages in the specified array and uninstalls those that are no longer present (for formulae and casks, it checks against the current_packages_file). For other types (go, rust, app_store, nix), it attempts uninstallation directly. It uses different uninstall commands based on the package type.  It removes the package from the database even if the uninstall command fails to prevent repeated attempts.
function uninstall_packages {
  local type="$1"
  local packages_array_name="$2"
  local current_packages_file="$3"
  local uninstall_cmd=""
  local overall_result=0 # Initialize to success

  case "$type" in
    "formula") uninstall_cmd="brew uninstall" ;;
    "cask") uninstall_cmd="brew uninstall --cask" ;;
    "go") uninstall_cmd="go uninstall" ;; # Or potentially just remove the binary
    "rust") uninstall_cmd="cargo uninstall" ;;
    "app_store") uninstall_cmd="mas uninstall" ;;
    *) error "Invalid package type: $type" ; return 1 ;;
  esac

  return "$overall_result" # Return 0 if all packages were processed, 1 if any uninstall failed.
}
