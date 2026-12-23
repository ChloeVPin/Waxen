# fish completion for waxen: find out why macOS won't open an app, disk image or installer

complete -c waxen -f

complete -c waxen -n "__fish_use_subcommand" -a diagnose -d "One plain answer"
complete -c waxen -n "__fish_use_subcommand" -a evidence -d "What Apple's tools said, without an answer"
complete -c waxen -n "__fish_use_subcommand" -a finder -d "Add or remove the Finder Quick Action"
complete -c waxen -n "__fish_use_subcommand" -l help -s h -d "Show help"
complete -c waxen -n "__fish_use_subcommand" -l version -s V -d "Print the version"

complete -c waxen -n "__fish_seen_subcommand_from finder; and not __fish_seen_subcommand_from install uninstall" -a install -d "Add \"Why Won't This Open?\" to Finder"
complete -c waxen -n "__fish_seen_subcommand_from finder; and not __fish_seen_subcommand_from install uninstall" -a uninstall -d "Remove the Quick Action"

set -l __waxen_target "not __fish_seen_subcommand_from finder"
complete -c waxen -n "$__waxen_target" -l details -d "The answer, then every check behind it"
complete -c waxen -n "$__waxen_target" -l share -d "The answer as Markdown, for a bug report"
complete -c waxen -n "$__waxen_target" -l json -d "The full report, for scripts"
complete -c waxen -n "$__waxen_target" -l no-color -d "No color, even in a terminal"

complete -c waxen -n "$__waxen_target" -a "(__fish_complete_suffix .app)" -d "App"
complete -c waxen -n "$__waxen_target" -a "(__fish_complete_suffix .dmg)" -d "Disk image"
complete -c waxen -n "$__waxen_target" -a "(__fish_complete_suffix .pkg)" -d "Installer"
