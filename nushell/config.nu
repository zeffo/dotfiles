# config.nu
#
# Installed by:
# version = "0.101.0"
#
# This file is used to override default Nushell settings, define
# (or import) custom commands, or run any other startup tasks.
# See https://www.nushell.sh/book/configuration.html
#
# This file is loaded after env.nu and before login.nu
#
# You can open this file in your default editor using:
# config nu
#
# See `help config nu` for more options
#
# You can remove these comments if you want or leave
# them for future reference.

use std/util "path add"

source ~/zoxide/.zoxide.nu
source ~/.config/nushell/theme.nu

$env.PROMPT_COMMAND = {
    [
        (ansi {fg: $theme.pink})
        (char -u e0b6)
        (ansi {fg: $theme.crust bg: $theme.pink attr: b})
        ($env.USER)
        (ansi {fg: $theme.pink bg: $theme.rosewater})
        (char -u e0bc)
        (ansi {fg: $theme.rosewater bg: $theme.flamingo})
        (char -u e0bc)
        (ansi {fg: $theme.flamingo bg: $theme.maroon})
        (char -u e0bc)
        (ansi {fg: $theme.maroon bg: $theme.red})
        (char -u e0bc)
        (ansi reset)
        (ansi {fg: $theme.base bg: $theme.red})
        ($env.PWD | str replace $nu.home-dir '~')
        (ansi {fg: $theme.red bg: $theme.base})
        (char -u e0b4)
        (ansi {fg: $theme.pink})
        (char newline)
        $"(char -u f4c8) "
    ] | str join
}
$env.PROMPT_INDICATOR = " "
$env.PROMPT_INDICATOR_VI_NORMAL = " "
$env.PROMPT_INDICATOR_VI_INSERT = " "
$env.PROMPT_MULTILINE_INDICATOR = "~  "

def in_git_repo [] {
    (
        do -i { git rev-parse --abbrev-ref HEAD }
        | complete
        | get stderr
        | is-empty
    )
}
$env.PROMPT_COMMAND_RIGHT = {
    let in_repo = in_git_repo
    if $in_repo {
        [
            (ansi reset)
            (ansi { fg: $theme.pink attr: b })
            (char -u e0b6)
            (ansi {fg: $theme.crust bg: $theme.pink })
            (git branch --show-current)
            (ansi {fg: $theme.pink bg: $theme.crust})
            (char -u e0b4)
        ] | str join
    } else {
        ""
    }
}

$env.config.show_banner = false

let MENU_STYLE = {
    text: $theme.pink
    selected_text: {fg: $theme.base, bg: $theme.pink, attr: b}
    description_text: {fg: $scheme.virtual_text, attr: i}
    selected_match_text: {fg: $theme.base, bg: $theme.pink, attr: bui}
    match_text: $theme.mauve
}

$env.config.edit_mode = "vi"
$env.config.buffer_editor = "nvim"
$env.config.cursor_shape.vi_insert = "line"
$env.config.cursor_shape.vi_normal = "block"
$env.config.history.sync_on_enter = true
$env.config.history.file_format = "sqlite"
$env.config.history.max_size = 5_000_000

$env.config.menus ++= [
    {
        name: completion_menu
        only_buffer_difference: false
        marker: " "
        type: {
            layout: columnar
            columns: 1
            col_width: 5
            col_padding: 2
        }
        style: $MENU_STYLE
    }
    {
        name: history_menu
        only_buffer_difference: true
        marker: " "
        type: {layout: list, page_size: 10}
        style: $MENU_STYLE
    }
]
$env.config.keybindings ++= [
    {
        name: complete_history_hint_word
        modifier: control
        keycode: space
        mode: [vi_normal vi_insert]
        event: {send: HistoryHintWordComplete}
    }
    {
        name: complete_history_hint
        modifier: control_alt
        keycode: space
        mode: [vi_normal vi_insert]
        event: {send: HistoryHintComplete}
    }
]

# Completers

let fish_completer = {|place: record|
    fish --command $'complete "--do-complete=($place.command | str join " ")"'
    | from tsv --flexible --noheaders --no-infer
    | rename value description
}

$env.config.completions.external.enable = true
$env.config.completions.external.max_results = 10
$env.config.completions.external.completer = {|place: record| match ($place.command | first) {
    _ => (do $fish_completer $place)
} }

# Custom

def rand_file_name [] {
    let randuuid = random uuid
    return $'/tmp/($randuuid).md'
}

def sp [fp?: string] {
    if ($fp | describe) == "nothing" {
        let path = rand_file_name
        nvim $path
        rm $path
    } else {
        nvim $fp
    }
}

def --env av [] {
    let venv = ls -af | where name =~ .venv
    if ($venv | is-not-empty) and (($venv | first | get type) == dir) {
        let path = $venv | first | get name
        nu -e $"overlay use ($path)/bin/activate.nu"
    } else {
        let poetry = poetry env activate | complete
        if ($poetry | get exit_code) == 0 {
            nu -e ($poetry | get stdout)
        }
    }
}

def fan [...args] {
    let dev = atmbrg scan-one
    atmbrg --device $dev ...$args
}

def --wrapped lavat [...args] {
    $env.TERM = "xterm-256color"
    term_lavat ...$args
}

def syu [] {
    topgrade --only cargo firmware go rustup system custom_commands
}

def compress [quality: int] {
    wl-paste | magick - -format PNG -quality $quality - | wl-copy
}

def c-complete [token: record] {
    let typed = $token.text
    if ($typed | str trim | is-empty) {
        return null
    }

    let contracted = $typed | str starts-with "~"
    let expanded = $typed | str starts-with $nu.home-dir
    let target = if $contracted {
        $typed | str replace "~" $nu.home-dir
    } else {
        $typed
    }

    # retract if contracted
    let rifc = {|p|
        if $expanded {
            $p | str replace "~" $nu.home-dir
        } else {
            $p | str replace $nu.home-dir "~"
        }
    }

    let zox = (
    zoxide query -l -s --exclude $env.PWD -- $target
    | lines
    | first 20
    | each {|row|
        let sp = $row | str trim | split row " " -n 2
        {
          value: (do $rifc ($sp | get 1))
          description: ($sp | get 0)
        }
      }
  )

    let done = $zox | get value

    let get_ls = {|path|
        ls -af $path
        | where type == dir
        | get name
        | where {|n| not ($n in $done) }
        | each {|n| { value: (do $rifc $n) } }
    }

    let local = (
    do $get_ls "."
  )

    let remote = (
    try {
      do $get_ls ($target | path split | slice 0..-1 | path join)
    } catch {
      []
    }
  )

    let results = (
        $zox
        | append $remote
        | append $local
        | uniq-by value
    )

    if ($results | is-empty) {
        return null
    }

    {
        options: {
            case_sensitive: false
            completion_algorithm: fuzzy
            positional: false
            sort: false
        }
        completions: $results
    }
}

export def --env c [...path: string@c-complete] {
    z ($path | str join " ")
}

export def v [...args: string] {
    if ($args | length) == 0 {
        nvim .
    } else {
        nvim ...$args
    }
}

export def --env sv [...paths: string] {
    sudo -e ($paths | str join " ")
}

# Aliases

alias gitui = gitui -t mocha.ron
alias fox = firefox-developer-edition
alias grep = rg
alias cat = bat
alias spire = spotify_player
alias tclock = tclock -c magenta
alias fetch = fastfetch
alias erd = erd -H

# Environment

path add ($nu.home-dir | path join ".cargo" "bin")
path add "/usr/local/bin"
path add ($nu.home-dir | path join "go" "bin")
path add ($nu.home-dir | path join ".local" "bin")
$env.BAT_THEME = "Catppuccin Mocha"
$env.EDITOR = "nvim"
$env.TERMINAL = "kitty"
$env.TERM = "kitty"

# Misc

$env.LS_COLORS = (vivid generate ~/.config/nushell/vivid_theme.yml)

# Interactive

pokeget random --hide-name
char newline
