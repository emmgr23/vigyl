#!/bin/zsh
#
# Reconstruit la bibliothèque YARA-X que Vigyl embarque (D100), et la range à sa place.
# Écrit le 23 septembre 2026 : la .a fait 85,5 Mo et n'est pas versionnée, il faut donc un
# chemin écrit pour la refaire, au lieu d'une commande retrouvée de mémoire.
set -eu
YX="${YARA_X:-$HOME/yara-x}"   # le clone de YARA-X
RACINE="$(cd "$(dirname "$0")/.." && pwd)"
COMMIT_ATTENDU="02a0ddd"       # celui mesuré par M12 ; en changer se décide, ça ne se subit pas
[ -d "$YX" ] || { echo "ÉCHEC : pas de clone YARA-X dans $YX."; exit 1 }
présent="$(git -C "$YX" rev-parse --short=7 HEAD)"
[ "$présent" = "$COMMIT_ATTENDU" ] || { echo "ÉCHEC : le clone est à $présent, M12 a mesuré $COMMIT_ATTENDU."; exit 1 }
cd "$YX"
cargo build --release -p yara-x-capi --features pulley --target-dir target-pulley
cp target-pulley/release/libyara_x_capi.a "$RACINE/Dependances/YaraX/"
cp capi/include/yara_x.h "$RACINE/Dependances/YaraX/"
echo "Rangée : $(ls -lh "$RACINE/Dependances/YaraX/libyara_x_capi.a")"
