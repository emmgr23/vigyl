# YARA-X embarqué dans Vigyl (D100)

- Source : https://github.com/VirusTotal/yara-x, licence BSD 3 clauses (attribution requise).
- Version : 1.20.0, commit 02a0ddd (28 août 2026).
- Construction : `cargo build --release -p yara-x-capi --features pulley --target-dir target-pulley`
  (Rust 1.98.1, Apple Silicon). Pulley interprète les conditions : aucune mémoire exécutable,
  donc pas d'entitlement `allow-jit` (banc M12, 23 septembre 2026).
- `libyara_x_capi.a` (85,5 Mo) n'est PAS versionnée : elle se reconstruit avec
  `Outils/construire-yara-x.sh`. `yara_x.h` et `module.modulemap` le sont.
