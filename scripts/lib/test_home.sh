# Source this. The suites read the game files, some heroes and diablo.ini under $HOME. make_test_home <folder> [<player's folder>]
# makes a home folder for them: links to the player's files, and a copy of diablo.ini without what would change the game under
# a suite ("Restrict to Shareware": no Rogue, no Sorcerer, other saves; "Game Mode": Hellfire; "Small Map": there from the start). The player's own files are only
# read.
make_test_home() {
  local from="${2:-$HOME/.local/share/diasurgical/devilution}" to="$1/.local/share/diasurgical/devilution" file
  mkdir -p "$to" "$1/.cache" "$1/.config" || return 1
  for file in "$from"/*; do
    [ -f "$file" ] && [ "$(basename "$file")" != diablo.ini ] && ln -s "$(realpath "$file")" "$to/"
  done
  neutral_options "$from" "$to"
}

neutral_options() { # <from> <to>
  [ ! -f "$1/diablo.ini" ] || sed -E 's/^Shareware=[0-9]+/Shareware=0/; s/^Game=[0-9]+/Game=1/; s/^Small Map=[0-9]+/Small Map=0/' "$1/diablo.ini" > "$2/diablo.ini"
}
