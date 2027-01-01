autoload -Uz vcs_info
autoload -Uz add-zsh-hook
setopt prompt_subst

zstyle ':vcs_info:*' enable git
zstyle ':vcs_info:git*' formats ' %b'

# colors
# https://unix.stackexchange.com/questions/124407/what-color-codes-can-i-use-in-my-bash-ps1-prompt

exists() {
  command -v "$1" >/dev/null 2>&1
}

bold() {
    echo -n "%B$1%b"
}

write() {
    local color content bold
    [[ -n "$1" ]] && color="%F{$1}" || color="%f"
    [[ -n "$2" ]] && content="$2" || content=""

    [[ -z "$2" ]] && content="$1"

    echo -n "$color"
    echo -n "$content"
    echo -n "%{%b%f%}"
}

is_git() {
    [[ $(command git rev-parse --is-inside-work-tree 2>/dev/null) == true ]]
}

PROMPT_SYMBOL='➜'
GIT_STATUS_INFO=""

# indicate a job (for example, vim) has been backgrounded
# If there is a job in the background, display a ✱
suspended_jobs() {
    local sj
    sj=$(jobs 2>/dev/null | tail -n 1)
    if [[ $sj == "" ]]; then
        echo ""
    else
        echo "%{%F{208}%}✱%f"
    fi
}

node_prompt() {
    [[ -f package.json || -d node_modules ]] || return

    local version=''
    local node_icon='\ue718'

    if exists node; then
        version=$(node -v 2>/dev/null)
    fi

    [[ -n version ]] || return

    write '029' "$node_icon $version"
}

git_status_done() {
    # Skip if job failed
    [[ $2 -ne 0 ]] && return

    local git_info="$3"
    local jobs_info="$(suspended_jobs)"

    # Build status line with spacing
    GIT_STATUS_INFO=""
    [[ -n "$git_info" ]] && GIT_STATUS_INFO=" $git_info"
    [[ -n "$jobs_info" ]] && GIT_STATUS_INFO="$GIT_STATUS_INFO $jobs_info"

    zle reset-prompt
}

git_status() {
    cd -q "$1"
    is_git || return

    vcs_info

    local git_branch="$vcs_info_msg_0_"
    git_branch="${git_branch#heads/}"
    git_branch="${git_branch/.../}"

    [[ -z "$git_branch" ]] && return

    local INDEX git_status=""

    GIT_SYMBOL=" "
    GIT_STATUS_ADDED=$(write '002' ' ')
    GIT_STATUS_MODIFIED=$(write '003' ' ')
    GIT_STATUS_UNTRACKED=$(write '009' ' ')
    GIT_STATUS_RENAMED=$(write '208' ' ')
    GIT_STATUS_DELETED=$(write '161' '󰮉 ')
    GIT_STATUS_STASHED=$(write '003' ' ')
    GIT_STATUS_UNMERGED=$(write '016' '󰧁 ')
    GIT_STATUS_AHEAD=$(write '012' ' ')
    GIT_STATUS_BEHIND=$(write '011' ' ')
    GIT_STATUS_DIVERGED=$(write '012' '󰧈 ')
    GIT_STATUS_CLEAN=$(write '002' ' ')

    INDEX=$(command git status --porcelain -b 2>/dev/null)

    # Check for untracked files
    if $(echo "$INDEX" | command grep -E '^\?\? ' &> /dev/null); then
        git_status="$GIT_STATUS_UNTRACKED$git_status"
    fi

    # Check for staged files
    if $(echo "$INDEX" | command grep '^A[ MDAU] ' &> /dev/null); then
        git_status="$GIT_STATUS_ADDED$git_status"
    elif $(echo "$INDEX" | command grep '^M[ MD] ' &> /dev/null); then
        git_status="$GIT_STATUS_ADDED$git_status"
    elif $(echo "$INDEX" | command grep '^UA' &> /dev/null); then
        git_status="$GIT_STATUS_ADDED$git_status"
    fi

    # Check for modified files
    if $(echo "$INDEX" | command grep '^[ MARC ]M ' &> /dev/null); then
        git_status="$GIT_STATUS_MODIFIED$git_status"
    fi

    # Check for renamed files
    if $(echo "$INDEX" | command grep '^R[ MD] ' &> /dev/null); then
        git_status="$GIT_STATUS_RENAMED$git_status"
    fi

    # Check for deleted files
    if $(echo "$INDEX" | command grep '^[MARCDU ]D ' &> /dev/null); then
        git_status="$GIT_STATUS_DELETED$git_status"
    elif $(echo "$INDEX" | command grep '^D[ UM] ' &> /dev/null); then
        git_status="$GIT_STATUS_DELETED$git_status"
    fi

    # Check for stashes
    if $(command git rev-parse --verify refs/stash >/dev/null 2>&1); then
        git_status="$GIT_STATUS_STASHED$git_status"
    fi

    # Check for unmerged files
    if $(echo "$INDEX" | command grep '^U[UDA] ' &> /dev/null); then
        git_status="$GIT_STATUS_UNMERGED$git_status"
    elif $(echo "$INDEX" | command grep '^AA ' &> /dev/null); then
        git_status="$GIT_STATUS_UNMERGED$git_status"
    elif $(echo "$INDEX" | command grep '^DD ' &> /dev/null); then
        git_status="$GIT_STATUS_UNMERGED$git_status"
    elif $(echo "$INDEX" | command grep '^[DA]U ' &> /dev/null); then
        git_status="$GIT_STATUS_UNMERGED$git_status"
    fi

    # Check whether branch is ahead
    local is_ahead=false
    if $(echo "$INDEX" | command grep '^## [^ ]\+ .*ahead' &> /dev/null); then
        is_ahead=true
    fi

    # Check whether branch is behind
    local is_behind=false
    if $(echo "$INDEX" | command grep '^## [^ ]\+ .*behind' &> /dev/null); then
        is_behind=true
    fi

    # Check wheather branch has diverged
    if [[ "$is_ahead" == true && "$is_behind" == true ]]; then
        git_status="$GIT_STATUS_DIVERGED$git_status"
    else
        [[ "$is_ahead" == true ]] && git_status="$GIT_STATUS_AHEAD$git_status"
        [[ "$is_behind" == true ]] && git_status="$GIT_STATUS_BEHIND$git_status"
    fi

    [[ -n "$git_status" ]] || git_status="$GIT_STATUS_CLEAN"

    write '241' "$git_branch"
    echo -n " "
    bold "$git_status"
}

async_init
async_start_worker vcs_info
async_register_callback vcs_info git_status_done

add-zsh-hook precmd () {
    # Just trigger async job, don't print anything
    # (directory will be part of PROMPT now)
    async_job vcs_info git_status "$PWD"
}

# Virtualenv prompt styling (green)
ZSH_THEME_VIRTUALENV_PREFIX="%F{002}("
ZSH_THEME_VIRTUALENV_SUFFIX=")%f "

case "$OSTYPE" in
darwin*)
    PROMPT_HOST=""
    ;;
linux*) # debian machines show host
    PROMPT_HOST="%B%F{013}%m%f%b "
    ;;
esac

export PROMPT=$'\n${PROMPT_HOST}$(virtualenv_prompt_info)%B%F{014}%~%f%b$GIT_STATUS_INFO\n%(?.%F{002}.%F{009})$PROMPT_SYMBOL%f '
