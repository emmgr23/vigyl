//  DossierIncident.swift
//  Vigyl
//
//  Le geste du jour du doute. Dans un incident, les minutes comptent et la mémoire lâche : un humain qui
//  vient de se faire avoir ferme des fenêtres au hasard et efface la preuve avant de l'avoir lue.
//  Vigyl exécute donc tout ce qui ne demande aucun jugement, dans le bon ordre, et écrit un dossier
//  autonome qu'on peut relire à froid ou tendre à quelqu'un.
//
//  Mesuré par M9 le 7 septembre 2026 : l'instantané APFS prend 388 ms sans privilège et sans boîte,
//  l'arbre complet des processus se lit en 1 ms. Le gel de la scène est donc gratuit.
//
//  RÈGLE ABSOLUE : le dossier ne contient AUCUN secret. Des chemins, des empreintes, des signatures, des
//  dates, des noms de processus. Jamais un contenu de fichier, jamais le presse-papiers, jamais une clé.

import Foundation

nonisolated struct RésultatIncident: Sendable {
    let dossier: URL
    let instantané: String?
    let processus: Int
    let durée: TimeInterval
    let avertissements: [String]
    let pointsÀRegarder: String
    /// Le même bloc, avec chaque fichier en lien markdown. Pour l'interface seulement : le fichier sur
    /// le disque garde le texte brut, qui se lit sans Vigyl.
    let pointsÀRegarderLiens: String
}

nonisolated enum DossierIncident {
    /// Relevés du journal repris dans le dossier. 500 : deux jours d'activité, assez pour remonter avant
    /// le premier signe sans faire du dossier une archive.
    static let relevésRepris = 500

    /// Les noms des produits d'accès à distance, en minuscules. Une liste de noms, pas une heuristique :
    /// elle se relit, elle se complète, et elle ne prétend jamais être exhaustive.
    static let motsAccèsDistant = ["teamviewer", "anydesk", "chromoting", "chrome remote", "nomachine",
                                   "vnc", "screenconnect", "logmein", "realvnc", "splashtop",
                                   "remoting_me2me", "sshd", "rustdesk", "parsec"]

    static func horodatage(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd-HHmmss"; f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: d)
    }

    private static func iso(_ d: Date) -> String { ISO8601DateFormatter().string(from: d) }

    /// Un champ TSV ne peut contenir ni tabulation ni retour à la ligne, sinon il décale toutes les
    /// colonnes de la ligne. Payé le 7 septembre 2026 : un `.git/config` contenait une tabulation
    /// littérale, et sa ligne dans surface.tsv avait six colonnes au lieu de cinq.
    ///
    /// ET AUCUN SECRET : une ligne de commande, une tâche cron ou un serveur MCP peuvent porter une clé dans leurs
    /// arguments, et le résumé promet qu'il n'y en a pas (audit du 27 décembre 2026).
    private static func champ(_ t: String) -> String {
        LecturePièceJointe.masqueUneCommande(t).replacingOccurrences(of: "\t", with: " ").replacingOccurrences(of: "\n", with: " ¶ ")
    }

    /// Écrit le dossier. Chaque partie est indépendante : si l'une échoue, elle laisse un avertissement
    /// dans le résumé et le reste est quand même écrit. Un dossier partiel vaut mieux qu'aucun dossier.
    static func écris(dans racine: URL,
                      maintenant: Date,
                      instantané: String?,
                      avertissementsAmont: [String],
                      processus: [ProcessusVu],
                      arrivées: [Arrivée],
                      persistance: [ÉlémentPersistance],
                      surface: [FichierExécutable],
                      contrôles: [Contrôle],
                      intégrité: IntégritéChaîne?,
                      relevés: [Relevé],
                      accessibilité: Bool) throws -> RésultatIncident {
        let début = Date()
        var avertissements = avertissementsAmont
        let dossier = racine.appendingPathComponent(horodatage(maintenant), isDirectory: true)
        try FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])

        func écrisFichier(_ nom: String, _ contenu: String) {
            do { try contenu.write(to: dossier.appendingPathComponent(nom), atomically: true, encoding: .utf8) }
            catch { avertissements.append(String(localized: "\(nom) non écrit : \(error.localizedDescription)", comment: "Texte de Vigyl")) }
        }

        // 1. L'arbre des processus, avec la lignée de chacun.
        let table = Dictionary(processus.map { ($0.pid, $0) }, uniquingKeysWith: { a, _ in a })
        var p = ["pid\tparent\tuid\tnaissance\tlignée\tcommande"]
        for proc in processus.sorted(by: { $0.naissance > $1.naissance }) {
            let lignée = Processus.lignée(de: proc.pid, dans: table).map(\.nom).joined(separator: " ← ")
            p.append(String(localized: "\(proc.pid)\t\(proc.ppid)\t\(proc.uid)\t\(iso(proc.naissance))\t\(lignée)\t\(champ(proc.ligne))", comment: "Texte de Vigyl"))
        }
        écrisFichier("processus.tsv", p.joined(separator: "\n"))

        // 2. Ce qui est entré.
        var a = ["nom\tnature\ttaille\tdate\tvenuDuRéseau\ttéléchargéPar\tteamID\tsignature\tchemin"]
        for x in arrivées {
            a.append(String(localized: "\(champ(x.nom))\t\(x.nature.rawValue)\t\(x.taille)\t\(iso(x.dateFichier))\t\(String(describing: x.venuDuRéseau))\t\(champ(x.téléchargéPar ?? ""))\t\(champ(x.teamID ?? ""))\t\(champ(x.signature ?? (x.nature.exécutable ? String(localized: "non lue") : String(localized: "sans objet"))))\t\(champ(x.chemin))", comment: "Texte de Vigyl"))
        }
        écrisFichier("arrivées.tsv", a.joined(separator: "\n"))

        // 3. Ce qui peut se relancer sans lui.
        var s = ["emplacement\tnom\tpremièreVue\tdernièreModification\tempreinte\tdétail\tidentifiant"]
        for x in persistance.sorted(by: { $0.premièreVue > $1.premièreVue }) {
            s.append(String(localized: "\(x.emplacement.rawValue)\t\(champ(x.nom))\t\(iso(x.premièreVue))\t\(iso(x.dernièreModification))\t\(x.empreinte.prefix(16))\t\(champ(x.détail))\t\(champ(x.id))", comment: "Texte de Vigyl"))
        }
        écrisFichier("persistance.tsv", s.joined(separator: "\n"))

        // 4. Ce qu'un outil exécute à l'ouverture.
        var f = ["famille\tchemin\tdernièreModification\tempreinte\tceQuIlLance"]
        for x in surface {
            f.append(String(localized: "\(x.famille.rawValue)\t\(champ(x.chemin))\t\(iso(x.dernièreModification))\t\(x.empreinte.prefix(16))\t\(champ(x.description))", comment: "Texte de Vigyl"))
        }
        écrisFichier("surface.tsv", f.joined(separator: "\n"))

        // 5. La posture, avec la commande qui la rejoue.
        var c = ["contrôle\tverdict\tcommande\tsortie"]
        for x in contrôles {
            c.append(String(localized: "\(champ(x.id))\t\(champ(x.verdict.texte))\t\(champ(x.commande))\t\(champ(x.trace))", comment: "Texte de Vigyl"))
        }
        écrisFichier("posture.tsv", c.joined(separator: "\n"))

        // 6. L'extrait du journal, tel quel, avec la chaîne.
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; e.dateEncodingStrategy = .millisecondsSince1970
        let lignes = relevés.prefix(relevésRepris).compactMap { r -> String? in
            guard let d = try? e.encode(r) else { return nil }
            return String(decoding: d, as: UTF8.self)
        }
        écrisFichier("journal-extrait.jsonl", lignes.joined(separator: "\n"))

        // 7. Le résumé, la première chose à lire.
        let àRegarder = contrôles.filter { if case .àRegarder = $0.verdict { true } else { false } }
        let duRéseau = arrivées.filter(\.venuDuRéseau).count
        // Ce qui ouvre la machine à quelqu'un d'autre. La liste est celle des produits, pas une heuristique :
        // un nom de produit se reconnaît sans jugement, et un faux positif ici ne coûte qu'une ligne à lire.
        // Ce qui tourne passe devant ce qui dort : un hôte d'accès distant avec un PID n'est pas
        // du même ordre qu'un désinstalleur au repos. Le tri est un fait, pas un verdict.
        let accèsDistant = persistance.filter { é in
            let t = (é.nom + " " + é.détail).lowercased()
            return Self.motsAccèsDistant.contains { t.contains($0) }
        }.sorted { a, b in
            let ta = a.détail.contains("pid 0") || !a.détail.hasPrefix("pid ")
            let tb = b.détail.contains("pid 0") || !b.détail.hasPrefix("pid ")
            return !ta && tb
        }
        // Ce que Vigyl n'a pas su lire. Un capteur qui tait son angle mort ment (D5).
        let illisibles = persistance.filter { CodeDonnée.code($0.détail) == CodeDonnée.sansProgramme }
        // Deux cas, pas un : la signature jamais lue, ET la signature lue qui dit « non signé ». Le
        // second est le plus intéressant des deux et il manquait, mesuré le 7 septembre 2026.
        let exécutablesNonSignés = arrivées.filter {
            guard $0.venuDuRéseau, $0.nature.exécutable else { return false }
            let s = CodeDonnée.code($0.signature ?? "")
            return s.isEmpty || s == CodeDonnée.signatureIllisible
        }
        let récents = processus.filter { maintenant.timeIntervalSince($0.naissance) < 3_600 }
            .sorted { $0.naissance > $1.naissance }
        // Les blocs vides sont RETIRÉS, pas laissés vides : une ligne blanche de plus dans un markdown
        // et le lecteur croit qu'il manque quelque chose.
        // `lien` décide de la forme : le fichier sur le disque garde du texte brut, l'interface reçoit
        // des liens markdown vers le chemin EXACT que ce code connaît déjà. Aucune détection de chemin
        // dans du texte : un chemin peut contenir des espaces et des parenthèses.
        func construis(lien: (_ texte: String, _ chemin: String) -> String) -> String {
            [
                àRegarder.isEmpty ? nil : String(localized: "**Défenses.** ", comment: "Bloc du dossier d'incident") + àRegarder.map { "\($0.nom) : \($0.verdict.texte)." }.joined(separator: " "),
                accèsDistant.isEmpty ? nil : String(localized: "**Accès à distance installés.** ", comment: "Texte de Vigyl") + String(localized: "\(accèsDistant.count) éléments capables d'ouvrir cette machine à quelqu'un d'autre, ce qui tourne en premier :\n", comment: "Accordé au pluriel par le catalogue") + accèsDistant.map { String(localized: "- \(lien($0.nom, $0.id)) dans \($0.emplacement.nom) : \(CodeDonnée.affiché($0.détail))", comment: "Ligne du dossier d'incident") + ($0.nom.lowercased().contains("uninstall") ? String(localized: "  *(le nom dit désinstalleur)*", comment: "Ligne du dossier d'incident") : "") }.joined(separator: "\n"),
                illisibles.isEmpty ? nil : String(localized: "**Angles morts de Vigyl.** ", comment: "Texte de Vigyl") + String(localized: "\(illisibles.count) éléments dont Vigyl n'a PAS su lire ce qu'ils lancent. Ce n'est pas un verdict sur eux, c'est un aveu sur Vigyl :\n", comment: "Accordé au pluriel par le catalogue") + illisibles.map { "- \(lien($0.nom, $0.id)) : \($0.id)" }.joined(separator: "\n"),
                exécutablesNonSignés.isEmpty ? nil : String(localized: "**Entrés du réseau, exécutables, sans signature valide.** ", comment: "Texte de Vigyl") + String(localized: "\(exécutablesNonSignés.count) fichiers :\n", comment: "Accordé au pluriel par le catalogue") + exécutablesNonSignés.prefix(20).map { "- \(lien($0.nom, $0.chemin)) (\($0.nature.texte), \(Octets.lisible($0.taille))), téléchargé par \($0.téléchargéPar ?? String(localized: "source inconnue")) : \($0.signature.map(CodeDonnée.affiché) ?? String(localized: "signature jamais lue"))" }.joined(separator: "\n"),
                récents.isEmpty ? nil : String(localized: "**Nés dans l'heure qui précède le gel.** \(récents.count) processus, les 20 plus récents :\n", comment: "Texte de Vigyl") + récents.prefix(20).map { "- pid \($0.pid), \(iso($0.naissance)) : \(lien(String(LecturePièceJointe.masqueUneCommande($0.ligne).prefix(160)), $0.chemin))" }.joined(separator: "\n"),
            ].compactMap { $0 }.joined(separator: "\n\n")
        }

        let blocsÀRegarder = construis { texte, _ in texte }
        let blocsAvecLiens = construis { texte, chemin in LiensFichiers.markdown(texte: texte, chemin: chemin) }

        // Les morceaux calculés d'abord : le gabarit traduit ne porte alors que des valeurs, jamais un
        // mot français niché dans une interpolation, qu'aucune traduction n'atteindrait.
        let texteInstantané = instantané ?? String(localized: "ÉCHEC, voir les avertissements", comment: "Dossier d'incident")
        let texteJournal = intégrité.map { i in
            let état = i.intacte ? String(localized: "intacte", comment: "Mot d'une trace") : String(localized: "CASSÉE", comment: "Mot d'une trace")
            return String(localized: "\(i.lignes) lignes, chaîne \(état)", comment: "Dossier d'incident")
        } ?? String(localized: "non vérifié", comment: "Dossier d'incident")
        let texteTête = intégrité?.tête ?? String(localized: "inconnue", comment: "Dossier d'incident")
        let sousTonCompte = processus.filter { $0.uid == getuid() }.count
        let textePosture = String(localized: "\(àRegarder.count) points à regarder", comment: "Accordé au pluriel par le catalogue")
            + (àRegarder.isEmpty ? "" : " : " + àRegarder.map(\.nom).joined(separator: ", "))
        let texteAccessibilité = accessibilité ? String(localized: "OUI", comment: "Mot d'un rapport de banc") : String(localized: "non", comment: "Mot d'un rapport de banc")
        let relevésÉcrits = min(relevés.count, relevésRepris)
        let texteAvertissements = avertissements.isEmpty ? ""
            : String(localized: "## Avertissements", comment: "Dossier d'incident") + "\n\n" + avertissements.map { "- \($0)" }.joined(separator: "\n")

        let résumé = String(localized: """
        # Dossier d'incident Vigyl, \(iso(maintenant))

        Produit à la demande de l'utilisateur du Mac. Vigyl a figé la scène AVANT toute analyse, du plus volatil au plus
        stable : arbre des processus, instantané du disque, scellement du journal, puis inventaires.

        **Vigyl n'y met aucun secret.** Des chemins, des empreintes, des signatures, des dates,
        des noms de processus et leurs commandes. Une clé écrite dans une commande est masquée quand Vigyl
        la reconnaît : relis `processus.tsv` avant de le donner à quelqu'un. Jamais un contenu de fichier,
        jamais le presse-papiers.

        ## La scène est gelée

        - Instantané APFS : \(texteInstantané)
        - Journal : \(texteJournal)
        - Tête de chaîne : \(texteTête)

        ## Ce qu'il y avait à cet instant

        - \(processus.count) processus, dont \(sousTonCompte) sous ton compte
        - \(arrivées.count) fichiers entrés ces 30 derniers jours, dont \(duRéseau) venus du réseau
        - \(persistance.count) éléments capables de se relancer sans toi
        - \(surface.count) fichiers qu'un outil exécute à l'ouverture
        - Posture : \(textePosture)
        - Vigyl détenait l'autorisation Accessibilité : \(texteAccessibilité)

        ## Ce qui mérite un regard

        Des FAITS, pas des verdicts. Vigyl ne sait pas si c'est toi qui l'as voulu, c'est la seule
        question qui compte et c'est à toi d'y répondre.

        \(blocsÀRegarder)

        ## Les fichiers de ce dossier

        - `processus.tsv` : l'arbre complet, avec la lignée de chaque processus et sa commande
        - `arrivées.tsv` : ce qui est entré, avec l'app qui l'a téléchargé et la signature
        - `persistance.tsv` : ce qui se relance sans toi
        - `surface.tsv` : ce qu'un outil exécute à l'ouverture d'un dossier
        - `posture.tsv` : l'état des défenses, avec la commande qui rejoue chaque contrôle
        - `journal-extrait.jsonl` : les \(relevésÉcrits) derniers relevés, chaînés

        ## Ce qu'il te reste à faire, dans cet ordre

        1. **Couper le réseau physiquement** si tu penses qu'une exfiltration est en cours : Wi-Fi coupé,
           câble débranché. N'éteins PAS la machine, éteindre efface la mémoire vive donc les preuves.
        2. Lire `processus.tsv` en commençant par les naissances les plus récentes.
        3. Ne rien supprimer aujourd'hui. La quarantaine de Vigyl est réversible, la suppression non.
        4. **Renouveler tes secrets depuis une AUTRE machine** : jetons, clés d'API, mots de passe des
           comptes ouverts sur ce Mac. Vigyl n'y touche jamais et ne les voit pas.

        \(texteAvertissements)
        """, comment: "Résumé du dossier d'incident, écrit dans résumé.md")
        écrisFichier("résumé.md", résumé)

        return RésultatIncident(dossier: dossier, instantané: instantané, processus: processus.count,
                                durée: Date().timeIntervalSince(début), avertissements: avertissements,
                                pointsÀRegarder: blocsÀRegarder,
                                pointsÀRegarderLiens: blocsAvecLiens)
    }
}
