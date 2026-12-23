# bash completion for waxen: find out why macOS won't open an app, disk image or installer
# Source this file from .bashrc, or put it in the bash-completion directory.

_waxen_complete() {
    local cur="${COMP_WORDS[COMP_CWORD]}" words="" paths=true typed line
    COMPREPLY=()

    if [[ ${COMP_CWORD} -gt 1 && "${COMP_WORDS[1]}" == "finder" ]]; then
        paths=false
        [[ ${COMP_CWORD} -eq 2 ]] && words="install uninstall"
    elif [[ "${cur}" == -* ]]; then
        paths=false
        words="--details --share --json --no-color --help"
        [[ ${COMP_CWORD} -eq 1 ]] && words="${words} --version"
    elif [[ ${COMP_CWORD} -eq 1 ]]; then
        words="diagnose evidence finder"
    fi

    while IFS= read -r line; do
        COMPREPLY+=("${line}")
    done < <(compgen -W "${words}" -- "${cur}")
    ${paths} || return 0

    # What was typed may be quoted or escaped. File names are plain, one per
    # line, so names with spaces stay whole. readline quotes the result.
    typed="${cur//\\/}"
    typed="${typed#[\"\']}"
    while IFS= read -r line; do
        case "${line}" in
            *.dmg | *.pkg) COMPREPLY+=("${line}") ;;
            *) [[ -d "${line/#\~/${HOME}}" ]] && COMPREPLY+=("${line}") ;;
        esac
    done < <(compgen -f -- "${typed}")
    return 0
}

complete -o filenames -F _waxen_complete waxen
