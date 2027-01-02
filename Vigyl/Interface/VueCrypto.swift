//  VueCrypto.swift
//  Vigyl
//
//  « Sous garde » et jamais « protégé » (D5) : la page dit ce qui est surveillé et depuis quand,
//  pas que l'argent est à l'abri. Une carte dit ce que la rubrique ne fait PAS encore.

import SwiftUI

private enum Taille {
    static let page: CGFloat = 32
    static let intro: CGFloat = 17
    static let titreCarte: CGFloat = 21
    static let nom: CGFloat = 19
    static let phrase: CGFloat = 16
    static let secondaire: CGFloat = 15
    static let chemin: CGFloat = 13
}

struct VueCrypto: View {
    @Environment(Vigie.self) private var vigie
    @Environment(Assistant.self) private var assistant
    @State private var filOuvert: Set<String> = []
    @State private var àDébloquer: Vigie.BlocageD106?

    var body: some View {
        let _ = SurveillantPrincipal.partagé.marque(String(localized: "dessin Crypto", comment: "Étiquette d'une pause de l'acteur principal"))
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("Garde crypto").font(.system(size: Taille.page, weight: .semibold))
                        Text("(expérimental)").font(.system(size: Taille.titreCarte, weight: .medium)).foregroundStyle(Thème.rouge)
                    }
                    .accessibilityElement(children: .combine)
                    Text("Une barrière invisible autour de tes portefeuilles crypto. Vigyl surveille ce qui y touche, te prévient, et bloque ce qu'il peut.")
                        .font(.system(size: Taille.intro)).foregroundStyle(Thème.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let c = vigie.coffre {
                    ForEach(vigie.blocagesD106.values.sorted { $0.depuis < $1.depuis }, id: \.clé) { b in blocage(b) }
                    let nonCoupées = c.apps.filter { $0.alerte && vigie.blocagesD106[$0.cléDAlerte] == nil }
                    if !nonCoupées.isEmpty { bandeauDAlerte(nonCoupées) }
                    BarrièreCrypto(coffre: c)
                    carteApplications(c).repère("crypto.apps")
                    carteNavigateurs(c).repère("crypto.extensions")
                    cartePressePapiers
                    carteLimites
                    // Le chemin vers le réglage, là où on se demande à quoi sert cette page.
                    HStack(spacing: 14) {
                        Text("Tu n'as pas de crypto ? Cette page peut disparaître.").font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire)
                        Button("Ouvrir les Réglages") { vigie.rubriqueDemandée = Rubrique.réglages.rawValue }.buttonStyle(.neutrePetit).fixedSize()
                    }
                    Text("Relu \(c.date.formatted(date: .omitted, time: .shortened)), en \(c.duréeMs) ms. Relu tout seul toutes les 15 minutes.")
                        .font(.system(size: Taille.chemin)).foregroundStyle(.tertiary)
                    ForEach(c.échecs, id: \.self) { e in
                        Label(e, systemImage: "exclamationmark.triangle").font(.system(size: Taille.secondaire)).foregroundStyle(Color.orange)
                    }
                } else {
                    HStack(spacing: 10) {
                        ProgressView().controlSize(.small)
                        Text("Lecture des signatures et des navigateurs…").font(.system(size: Taille.phrase)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1180, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .task { await vigie.relisLeCoffre() }
    }

    // MARK: D106, l'app coupée

    private func blocage(_ b: Vigie.BlocageD106) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            // LA CARTE DE BLOCAGE DE LA MAQUETTE VIGYL 2 : la main dans un carré rouge, le titre et son
            // point d'état, la phrase, puis le chemin et les identités en puces.
            HStack(alignment: .top, spacing: 16) {
                CarréTeinté(symbole: b.filtreActif ? "hand.raised.fill" : "exclamationmark.triangle.fill", couleur: Thème.rouge, côté: 46)
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(b.filtreActif
                             ? String(localized: "Vigyl a coupé le réseau de \(b.nom)", comment: "Crypto, blocage D106")
                             : String(localized: "\(b.nom) aurait dû être coupée", comment: "Crypto, blocage D106"))
                            .font(.system(size: Taille.titreCarte, weight: .semibold))
                        if b.filtreActif {
                            PointDÉtat(texte: String(localized: "Coupée depuis \(b.depuis.formatted(date: .omitted, time: .shortened))", comment: "Crypto, blocage D106"), couleur: Thème.rouge)
                        }
                    }
                    Text(b.filtreActif
                         ? String(localized: "Sa signature n'est plus celle que Vigyl connaissait, et c'est ainsi que les voleurs remplacent une app de portefeuille. Depuis \(b.depuis.formatted(date: .omitted, time: .shortened)), elle ne peut plus rien envoyer : rien ne presse, prends le temps de regarder.", comment: "Crypto, blocage D106")
                         : String(localized: "Sa signature n'est plus celle que Vigyl connaissait, mais le filtre réseau de Vigyl n'est pas actif : rien n'a pu être coupé. Active le dans Réseau, ou quitte cette app tout de suite.", comment: "Crypto, blocage D106"))
                        .font(.system(size: Taille.phrase)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        puce((b.chemin as NSString).abbreviatingWithTildeInPath, symbole: "folder")
                        ForEach(b.identités, id: \.self) { puce($0, mono: true) }
                    }
                    .padding(.top, 2)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                ÉtiquetteDeSection(titre: String(localized: "Ce que tu fais maintenant", comment: "Crypto, blocage D106"))
                étape(1, String(localized: "Ne l'ouvre pas, et ne tape ta phrase de récupération nulle part sur ce Mac.", comment: "Crypto, étape D106"))
                étape(2, String(localized: "Demande-toi si tu l'as mise à jour ou réinstallée toi-même aujourd'hui, et d'où elle venait.", comment: "Crypto, étape D106"))
                étape(3, String(localized: "Si tu n'en es pas sûr : mets-la à la corbeille, puis réinstalle-la depuis le site officiel de l'éditeur, que tu tapes toi-même dans le navigateur.", comment: "Crypto, étape D106"))
                étape(4, String(localized: "Si tu as tapé ta phrase dans cette app depuis le changement : depuis un autre appareil que ce Mac, crée un nouveau portefeuille et déplace y tes fonds.", comment: "Crypto, étape D106"))
                étape(5, String(localized: "Pose tes questions à l'assistant : il voit ce que l'app a tenté sur le réseau, mais il ne peut pas la débloquer.", comment: "Crypto, étape D106"))
            }
            HStack(spacing: 10) {
                if let id = b.identités.first {
                    Button { assistant.explique(.applicationRéseau(identifiant: id), vigie: vigie) } label: {
                        Label("Demander à l'assistant", systemImage: "sparkles")
                    }
                    .buttonStyle(.plein)
                }
                Button("Afficher dans le Finder") { RévèleDansFinder.révèle(b.chemin) }
                    .buttonStyle(.neutre)
                Spacer()
                if b.filtreActif {
                    Button("Débloquer…") { àDébloquer = b }
                        .buttonStyle(.neutre)
                        .help("Seulement si tu es sûr que c'est une fausse alerte")
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Une teinte rouge à peine posée sur la carte grise, et un liseré rouge : la seule carte rouge.
        .background(Thème.rouge.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous))
        .surfaceDeCarte(rayon: 18)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Thème.rouge.opacity(0.4), lineWidth: 1))
        .confirmationDialog(String(localized: "Débloquer \(àDébloquer?.nom ?? "") ?", comment: "Crypto, confirmation D106"),
                            isPresented: Binding(get: { àDébloquer?.clé == b.clé }, set: { if !$0 { àDébloquer = nil } })) {
            Button(String(localized: "Oui, c'est une fausse alerte, débloquer", comment: "Crypto, confirmation D106"), role: .destructive) {
                vigie.débloqueD106(b.clé)
                àDébloquer = nil
            }
            Button("Annuler", role: .cancel) { àDébloquer = nil }
        } message: {
            Text("Fais le seulement si tu sais d'où vient cette version : mise à jour par toi, depuis le site officiel de l'éditeur. Elle pourra de nouveau tout envoyer.")
        }
    }

    private func étape(_ n: Int, _ texte: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(n)").font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Thème.texteSecondaire)
                .frame(width: 22, height: 22).background(Color.primary.opacity(0.07), in: .circle)
            Text(texte).font(.system(size: Taille.phrase)).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: L'alerte

    private func bandeauDAlerte(_ apps: [AppPortefeuille]) -> some View {
        HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: "exclamationmark.triangle.fill", couleur: Thème.rouge, côté: 46)
            VStack(alignment: .leading, spacing: 6) {
                Text(apps.count == 1 ? String(localized: "Une application de portefeuille n'a pas la signature attendue", comment: "Crypto, bandeau")
                                     : String(localized: "\(apps.count) applications de portefeuille n'ont pas la signature attendue", comment: "Crypto, bandeau"))
                    .font(.system(size: Taille.nom, weight: .semibold))
                Text("Ne l'ouvre pas et ne tape aucune phrase de récupération tant que tu n'as pas vérifié d'où elle vient. Réinstalle-la depuis le site officiel de l'éditeur, que tu tapes toi-même dans le navigateur.")
                    .font(.system(size: Taille.phrase)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Thème.rouge.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous))
        .surfaceDeCarte(rayon: 18)
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Thème.rouge.opacity(0.4), lineWidth: 1))
    }

    // MARK: Les applications

    private func carteApplications(_ c: ÉtatDuCoffre) -> some View {
        carte(titre: String(localized: "Tes applications de portefeuille", comment: "Crypto, titre de carte"),
              symbole: "app.badge.checkmark",
              phrase: String(localized: "Vigyl retient l'équipe qui signe chaque application la première fois qu'il la voit, et la compare à chaque lecture. Un voleur qui remplace l'application par une copie ne peut pas la signer au nom de l'éditeur sans lui avoir volé son certificat.", comment: "Crypto, phrase de carte")) {
            let portefeuilles = c.apps.filter { !$0.navigateur }
            if portefeuilles.isEmpty {
                Text(vigie.applicationsVues == 0
                     ? String(localized: "L'inventaire des applications n'est pas encore terminé. Reviens dans une minute.", comment: "Crypto")
                     : String(localized: "Aucune application de portefeuille trouvée parmi les \(vigie.applicationsVues) applications de ce Mac.", comment: "Crypto"))
                    .font(.system(size: Taille.phrase)).foregroundStyle(.secondary)
            } else {
                ForEach(portefeuilles) { a in
                    ficheApplication(a, événements: c.événements[a.chemin] ?? [], relu: c.date)
                    if a.id != portefeuilles.last?.id { Divider().padding(.vertical, 4) }
                }
            }
        }
    }

    private func ficheApplication(_ a: AppPortefeuille, événements: [ÉvénementDuCoffre], relu: Date) -> some View {
        let teinte: Color = a.alerte ? Thème.rouge : (a.gardéeDepuis != nil ? Thème.vert : Thème.texteTertiaire)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: a.chemin))
                    .resizable().frame(width: 40, height: 40)
                    .frame(width: 56, height: 56)
                    .background(teinte.opacity(0.15), in: .rect(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(a.nom).font(.system(size: Taille.nom, weight: .semibold))
                        Text(a.version).font(.system(size: Taille.chemin, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                        pastille(a)
                    }
                    Text(a.résumé).font(.system(size: Taille.phrase))
                        .foregroundStyle(a.alerte ? Thème.rouge : Thème.texteSecondaire)
                        .fixedSize(horizontal: false, vertical: true)
                    Text((a.chemin as NSString).abbreviatingWithTildeInPath)
                        .font(.system(size: Taille.chemin, design: .monospaced)).foregroundStyle(Thème.texteTertiaire).textSelection(.enabled)
                }
                Spacer(minLength: 12)
                if a.gardéeDepuis != nil {
                    Button("Ne plus garder") { Task { await vigie.libèreDuCoffre(a) } }
                        .buttonStyle(.neutre)
                } else {
                    Button { Task { await vigie.gardeLeCoffre(a) } } label: {
                        Label("Garder", systemImage: "eye")
                    }
                    .buttonStyle(.plein)
                    .help("Vigyl relit sa signature toutes les 15 minutes, note chaque mise à jour et te prévient si l'éditeur change.")
                }
            }
            if a.gardéeDepuis != nil {
                ceQueVigylSurveille(a, relu: relu)
                if !événements.isEmpty { fil(a, événements) }
            }
        }
    }

    private func pastille(_ a: AppPortefeuille) -> some View {
        let (texte, teinte): (String, Color) = {
            if vigie.blocagesD106[a.cléDAlerte] != nil { return (String(localized: "Coupée par Vigyl", comment: "Crypto, pastille"), Thème.rouge) }
            if a.alerte { return (String(localized: "À regarder", comment: "Crypto, pastille"), Thème.rouge) }
            if let d = a.gardéeDepuis {
                return (String(localized: "Sous garde depuis le \(d.formatted(date: .abbreviated, time: .omitted))", comment: "Crypto, pastille"), Thème.vert)
            }
            return (String(localized: "Pas sous garde", comment: "Crypto, pastille"), Thème.texteSecondaire)
        }()
        // LE POINT D'ÉTAT DE NEMEKA, plus la capsule teintée : la couleur sur le point et le mot seuls.
        return PointDÉtat(texte: texte, couleur: teinte)
    }

    /// CE QUE VIGYL FAIT VRAIMENT POUR CET ÉLÉMENT, et ce qu'il ne fait pas encore. Une coche pour
    /// ce qui tourne, un cercle pointillé pour ce qui viendra : rien n'est promis sans être construit.
    private func ceQueVigylSurveille(_ a: AppPortefeuille, relu: Date) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Ce que Vigyl surveille pour elle", comment: "Crypto, surveillance"))
            ligneDeGarde(true, String(localized: "Sa signature et son éditeur, toutes les 15 minutes. Dernière lecture à \(relu.formatted(date: .omitted, time: .shortened)).", comment: "Crypto, surveillance"))
            ligneDeGarde(true, String(localized: "Ses mises à jour : chaque nouvelle version est notée, avec l'équipe qui la signe.", comment: "Crypto, surveillance"))
            ligneDeGarde(true, String(localized: "Une notification et une ligne rouge dans « À traiter » si l'éditeur change ou si elle n'est plus signée.", comment: "Crypto, surveillance"))
            ligneDeGarde(false, String(localized: "Quand elle s'ouvre, et à qui elle parle sur le réseau : à venir.", comment: "Crypto, surveillance"))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeChamp(rayon: 12)
    }

    private func ligneDeGarde(_ actif: Bool, _ texte: String) -> some View {
        Label {
            Text(texte).font(.system(size: Taille.secondaire)).foregroundStyle(actif ? Thème.texte : Thème.texteSecondaire)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: actif ? "checkmark.circle.fill" : "circle.dashed")
                .foregroundStyle(actif ? Thème.vert : Thème.texteTertiaire)
        }
    }

    /// LE FIL : ce qui est arrivé à l'élément. Le normal en gris, l'inhabituel en rouge.
    private func fil(_ a: AppPortefeuille, _ événements: [ÉvénementDuCoffre]) -> some View {
        let ouvert = filOuvert.contains(a.chemin)
        // 4 événements visibles : un regard suffit, au delà le fil se déplie à la demande.
        let visibles = ouvert ? événements : Array(événements.prefix(4))
        return VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: String(localized: "Ce qui lui est arrivé", comment: "Crypto, fil"))
            ForEach(visibles) { e in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(e.date.formatted(date: .abbreviated, time: .shortened))
                        .font(.system(size: Taille.chemin, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                        .lineLimit(1).fixedSize()
                        .frame(minWidth: 180, alignment: .leading)
                    Circle().fill(e.inhabituel ? Thème.rouge : Thème.texteTertiaire).frame(width: 7, height: 7)
                    Text(e.texte).font(.system(size: Taille.secondaire))
                        .foregroundStyle(e.inhabituel ? Thème.rouge : Thème.texte)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if événements.count > 4 {
                Button(ouvert ? String(localized: "Réduire", comment: "Crypto") : String(localized: "Tout le fil, \(événements.count) événements", comment: "Crypto")) {
                    withAnimation(.snappy(duration: 0.2)) {
                        if ouvert { filOuvert.remove(a.chemin) } else { filOuvert.insert(a.chemin) }
                    }
                }
                .buttonStyle(.borderless).font(.system(size: Taille.secondaire))
            }
        }
    }

    // MARK: Les navigateurs

    private func carteNavigateurs(_ c: ÉtatDuCoffre) -> some View {
        carte(titre: String(localized: "Tes navigateurs", comment: "Crypto, titre de carte"),
              symbole: "globe",
              phrase: String(localized: "Chaque navigateur est gardé comme une app de portefeuille : sa signature, son éditeur, ses mises à jour. MetaMask et les autres extensions gardent leur coffre dans le dossier du navigateur ; Vigyl dit si macOS le laisse lire ce dossier, et quelles extensions de portefeuille il y trouve.", comment: "Crypto, phrase de carte")) {
            // LES NAVIGATEURS EUX MÊMES, gardés comme les portefeuilles : même fiche, même anneau
            // de couleur, même « Garder ». Leur signature se lit sans autorisation de macOS.
            let navigateurs = c.apps.filter(\.navigateur)
            ForEach(navigateurs) { a in
                ficheApplication(a, événements: c.événements[a.chemin] ?? [], relu: c.date)
                Divider().padding(.vertical, 4)
            }
            if c.navigateurs.contains(where: { if case .refusé = $0.lecture { true } else { false } }) {
                accèsComplet
            }
            if c.navigateurs.isEmpty {
                Text("Aucun navigateur connu trouvé.").font(.system(size: Taille.phrase)).foregroundStyle(Thème.texteSecondaire)
            }
            ForEach(c.navigateurs) { n in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(n.navigateur).font(.system(size: Taille.nom, weight: .semibold))
                        Spacer(minLength: 12)
                        switch n.lecture {
                        case .lu:
                            let àVérifier = n.extensions.filter { $0.verdict != .officielle && $0.verdict != .reconnue }.count
                            let alarmes = n.extensions.filter(\.verdict.alarme).count
                            PointDÉtat(texte: n.extensions.isEmpty
                                       ? String(localized: "Aucune extension de portefeuille", comment: "Crypto, navigateur")
                                       : àVérifier == 0
                                       ? String(localized: "\(n.extensions.count) extensions de portefeuille, toutes officielles ou reconnues", comment: "Crypto, navigateur ; accordé au pluriel par le catalogue")
                                       : String(localized: "\(àVérifier) sur \(n.extensions.count) à vérifier", comment: "Crypto, navigateur : extensions que Vigyl n'a pas pu juger ; accordé au pluriel par le catalogue"),
                                       couleur: alarmes > 0 ? Thème.rouge : àVérifier > 0 ? Thème.orange : Thème.texteSecondaire)
                        case .refusé:
                            PointDÉtat(texte: String(localized: "Vérification désactivée", comment: "Crypto, navigateur"), couleur: Thème.texteTertiaire)
                        case .absent: EmptyView()
                        }
                    }
                    ForEach(n.extensions) { e in ligneExtension(e) }
                }
                if n.id != c.navigateurs.last?.id { Divider() }
            }
        }
    }

    /// L'AVERTISSEMENT DE L'ACCÈS COMPLET AU DISQUE, avec le bouton qui ouvre le bon réglage.
    private var accèsComplet: some View {
        HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: "lock.shield", couleur: Thème.orange, côté: 40)
            VStack(alignment: .leading, spacing: 6) {
                Text("La vérification des extensions est désactivée").font(.system(size: Taille.nom - 2, weight: .semibold))
                Text("Pour vérifier chaque extension de portefeuille de tes navigateurs (l'identifiant officiel, une installation depuis la boutique, l'empreinte de la boutique), donne à Vigyl l'accès complet au disque. Sans lui, macOS refuse à Vigyl la lecture de leurs dossiers et la vérification reste désactivée. Vigyl n'y lit que le dossier des extensions, jamais ton coffre.")
                    .font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        // L'URL du panneau « Accès complet au disque ». `hypothèse` sur macOS 27 : si
                        // elle ne mène plus au bon panneau, macOS ouvre Confidentialité et sécurité.
                        if let u = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") { NSWorkspace.shared.open(u) }
                    } label: { Label("Ouvrir l'accès complet au disque", systemImage: "lock.open") }
                    .buttonStyle(.plein)
                    Text("Puis quitte et rouvre Vigyl.").font(.system(size: Taille.chemin)).foregroundStyle(Thème.texteTertiaire)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Thème.orange.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous))
    }

    /// Une extension : son nom et sa version, son identifiant, et le verdict dans la couleur de son
    /// sens. Vert seulement pour l'officielle installée depuis la boutique avec son empreinte.
    private func ligneExtension(_ e: ExtensionDePortefeuille) -> some View {
        let (texte, couleur, phrase): (String, Color, String) = {
            switch e.verdict {
            case .officielle:
                return (String(localized: "Officielle", comment: "Crypto, verdict d'extension"), Thème.vert,
                        e.navigateur == "Firefox"
                        ? String(localized: "L'identifiant de la boutique de Mozilla, signée par Mozilla.", comment: "Crypto, verdict d'extension")
                        : String(localized: "L'identifiant de la boutique, installée depuis la boutique, avec son empreinte.", comment: "Crypto, verdict d'extension"))
            case .imitation(let officiel):
                return (String(localized: "Imitation", comment: "Crypto, verdict d'extension"), Thème.rouge,
                        String(localized: "Elle porte le nom d'un portefeuille connu, mais pas son identifiant (l'officiel est \(officiel)). Ne tape aucune phrase de récupération dedans et retire la du navigateur.", comment: "Crypto, verdict d'extension"))
            case .horsBoutique(let emplacement):
                return (String(localized: "Hors de la boutique", comment: "Crypto, verdict d'extension"), Thème.rouge,
                        emplacement == 8
                        ? String(localized: "Chargée par une ligne de commande au lancement du navigateur, pas installée depuis la boutique. C'est la méthode des voleurs : retire la.", comment: "Crypto, verdict d'extension")
                        : String(localized: "Chargée à la main (mode développeur), pas installée depuis la boutique. Si ce n'est pas toi, retire la.", comment: "Crypto, verdict d'extension"))
            case .sansEmpreinte:
                return (String(localized: "Sans empreinte", comment: "Crypto, verdict d'extension"), Thème.orange,
                        e.navigateur == "Firefox"
                        ? String(localized: "L'identifiant officiel, mais Firefox n'a pas noté la signature de Mozilla dans son fichier : Vigyl ne peut pas dire qu'elle vient de la boutique.", comment: "Crypto, verdict d'extension")
                        : String(localized: "L'identifiant officiel, mais l'empreinte de la boutique manque : ses fichiers ne peuvent pas être comparés à ceux de la boutique.", comment: "Crypto, verdict d'extension"))
            case .nonSignéeParMozilla:
                return (String(localized: "Pas signée par Mozilla", comment: "Crypto, verdict d'extension"), Thème.rouge,
                        String(localized: "Firefox refuse normalement une extension que Mozilla n'a pas signée : celle ci est entrée en contournant cette règle. Ne tape aucune phrase de récupération dedans et retire la de Firefox.", comment: "Crypto, verdict d'extension"))
            case .reconnue:
                return (String(localized: "Reconnue par toi", comment: "Crypto, verdict d'extension"), Thème.bleu,
                        String(localized: "Tu as vérifié sa page sur la boutique. Une autre extension du même nom avec un autre identifiant sera signalée comme imitation.", comment: "Crypto, verdict d'extension"))
            case .nonVérifiée:
                return (String(localized: "À vérifier", comment: "Crypto, verdict d'extension"), Thème.orange,
                        e.navigateur == "Firefox" && e.empreinte
                        ? String(localized: "Mozilla l'a signée, mais Vigyl ne connaît pas ce portefeuille : il ne peut pas dire si c'est le vrai. Avant d'y taper ta phrase de récupération, ouvre sa page sur la boutique de Mozilla et vérifie l'éditeur, le nombre d'utilisateurs et le lien vers le site officiel du portefeuille. Si la page est introuvable, Mozilla ne la propose plus. Si c'est bien lui, dis le à Vigyl.", comment: "Crypto, verdict d'extension")
                        : String(localized: "Vigyl ne connaît pas ce portefeuille : il ne peut pas dire si c'est le vrai. Avant d'y taper ta phrase de récupération, ouvre sa page sur la boutique et vérifie l'éditeur, le nombre d'utilisateurs et le lien vers le site officiel du portefeuille. Si c'est bien lui, dis le à Vigyl.", comment: "Crypto, verdict d'extension"))
            }
        }()
        return HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: "puzzlepiece.extension", couleur: couleur, côté: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(e.nom).font(.system(size: Taille.secondaire + 1, weight: .semibold))
                    Text(e.version).font(.system(size: Taille.chemin, design: .monospaced)).foregroundStyle(Thème.texteTertiaire)
                    PointDÉtat(texte: texte, couleur: couleur)
                }
                Text(phrase).font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(e.identifiant) · \(e.profil)").font(.system(size: Taille.chemin, design: .monospaced))
                    .foregroundStyle(Thème.texteTertiaire).textSelection(.enabled)
                if e.verdict == .nonVérifiée, e.navigateur == "Firefox" ? e.empreinte : (e.emplacement == 1 && e.empreinte) {
                    HStack(spacing: 8) {
                        Button {
                            let page = e.navigateur == "Firefox"
                                ? "https://addons.mozilla.org/firefox/addon/\(e.identifiant.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed.subtracting(CharacterSet(charactersIn: "{}"))) ?? e.identifiant)/"
                                : "https://chromewebstore.google.com/detail/\(e.identifiant)"
                            if let u = URL(string: page) { NSWorkspace.shared.open(u) }
                        } label: { Label("Voir sur la boutique", systemImage: "arrow.up.right.square") }
                        .buttonStyle(.neutrePetit)
                        Button("Je la reconnais") { Task { await vigie.reconnaîtExtension(e) } }
                            .buttonStyle(.neutrePetit)
                            .help("Seulement après avoir vérifié sa page : l'éditeur, les utilisateurs, le lien vers le site officiel.")
                    }
                    .padding(.top, 4)
                }
            }
        }
        .padding(.leading, 4)
    }

    private struct ÉtatDuPressePapiers: View {
        @Environment(Vigie.self) private var vigie
        var body: some View {
            let actif: Bool = { if case .actif = vigie.états[.intention] ?? .aveugle(raison: .pasConstruit) { return true }; return false }()
            HStack(alignment: .top, spacing: 14) {
                CarréTeinté(symbole: "doc.on.clipboard", couleur: actif ? Thème.vert : Thème.texteTertiaire, côté: 40)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 10) {
                        Text("Chaque copie est regardée").font(.system(size: Taille.nom - 2, weight: .semibold))
                        PointDÉtat(texte: actif ? String(localized: "Actif", comment: "État d'un capteur") : String(localized: "Aveugle", comment: "État d'un capteur"),
                                   couleur: actif ? Thème.vert : Thème.texteTertiaire)
                    }
                    Text(vigie.remplacementsDAdresse.isEmpty
                         ? String(localized: "Aucun remplacement vu depuis le lancement de Vigyl.", comment: "Crypto, presse-papiers")
                         : String(localized: "\(vigie.remplacementsDAdresse.count) remplacements vus depuis le lancement de Vigyl.", comment: "Crypto, presse-papiers"))
                        .font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire)
                }
            }
        }
    }

    private var carteLimites: some View {
        carte(titre: String(localized: "Ce que cette rubrique ne fait pas encore", comment: "Crypto, titre de carte"),
              symbole: "eye.slash",
              phrase: String(localized: "Elle se construit étape par étape, chaque protection mesurée avant d'être écrite.", comment: "Crypto, phrase de carte")) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach([
                    String(localized: "Une phrase de récupération écrite en clair dans un fichier : à venir.", comment: "Crypto, limite"),
                    String(localized: "La vigilance renforcée pendant que ton portefeuille est ouvert : à venir.", comment: "Crypto, limite"),
                    String(localized: "Un programme qui lit le dossier d'une extension de portefeuille : à venir.", comment: "Crypto, limite"),
                ], id: \.self) { t in
                    ligneDeGarde(false, t)
                }
            }
        }
    }

    private func puce(_ texte: String, symbole: String? = nil, mono: Bool = false) -> some View {
        HStack(spacing: 6) {
            if let symbole { Image(systemName: symbole).font(.system(size: 11)) }
            Text(texte).font(mono ? .system(size: 12.5, design: .monospaced) : .system(size: 12.5)).lineLimit(1).truncationMode(.middle)
        }
        .foregroundStyle(Thème.texteSecondaire)
        .padding(.horizontal, 9).padding(.vertical, 3)
        .background(Color.primary.opacity(0.03), in: .rect(cornerRadius: Thème.rayonPuce, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Thème.rayonPuce, style: .continuous).strokeBorder(Thème.liseréFort, lineWidth: 1))
        .textSelection(.enabled)
    }

    // MARK: Le presse papiers

    private var cartePressePapiers: some View {
        carte(titre: String(localized: "Presse-papiers", comment: "Crypto, titre de carte"),
                     symbole: "doc.on.clipboard",
                     phrase: String(localized: "Une adresse remplacée en 2 secondes au plus par une autre de la même famille vide le presse-papiers : la fausse adresse ne peut pas être collée. Vigyl ne garde jamais l'adresse, seulement sa forme.", comment: "Crypto, phrase de carte")) {
            ÉtatDuPressePapiers()
            ForEach(vigie.remplacementsDAdresse) { r in
                Divider()
                HStack(alignment: .top, spacing: 14) {
                    CarréTeinté(symbole: "doc.on.clipboard", couleur: Thème.orange, côté: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 10) {
                            Text(String(localized: "Adresse remplacée · \(r.date.formatted(date: .omitted, time: .shortened))", comment: "Crypto, presse-papiers"))
                                .font(.system(size: Taille.nom - 2, weight: .semibold))
                            PointDÉtat(texte: r.vidé ? String(localized: "Vidé", comment: "Crypto, presse-papiers") : String(localized: "Pas vidé, ne colle pas", comment: "Crypto, presse-papiers"), couleur: r.vidé ? Thème.orange : Thème.rouge)
                        }
                        Text(r.vu
                             ? String(localized: "\(r.avant) devenue \(r.après), \(r.délaiMs) ms après ta copie, dans \(r.premierPlan ?? "?").", comment: "Crypto, presse-papiers")
                             : String(localized: "\(r.après) écrite par dessus ta copie en moins de \(r.délaiMs) ms, dans \(r.premierPlan ?? "?").", comment: "Crypto, presse-papiers"))
                            .font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    if !vigie.alertesVues.contains(r.id) {
                        Button("C'est OK") { vigie.marqueVue(r.id) }.buttonStyle(.neutrePetit)
                    }
                }
            }
        }
    }

    private func carte<Contenu: View>(titre: String, symbole: String, phrase: String,
                                      @ViewBuilder contenu: () -> Contenu) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ÉtiquetteDeSection(titre: titre)
                .accessibilityLabel(Text(titre))
                .help(titre)
            Text(phrase).font(.system(size: Taille.secondaire - 1)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) { contenu() }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceDeCarte()
                .padding(.top, 4)
        }
    }
}

// MARK: - La barrière

private struct BarrièreCrypto: View {
    let coffre: ÉtatDuCoffre
    @Environment(Vigie.self) private var vigie

    private struct Entrée: Identifiable {
        let id: Int, symbole: String, titre: String, phrase: String, état: String, couleur: Color
    }

    private var entrées: [Entrée] {
        let apps = coffre.apps.filter { !$0.navigateur }, douteuses = apps.filter(\.alerte).count
        let filtre = vigie.étapeNarc == .filtreConfiguré || vigie.blocagesD106.values.contains(where: \.filtreActif)
        let lues = coffre.navigateurs.flatMap(\.extensions), alarmes = lues.filter(\.verdict.alarme).count
        let refusé = coffre.navigateurs.contains { if case .refusé = $0.lecture { true } else { false } }
        let écoute: Bool = { if case .actif = vigie.états[.intention] ?? .aveugle(raison: .pasConstruit) { return true }; return false }()
        return [
            Entrée(id: 0, symbole: "macwindow", titre: String(localized: "L'application de portefeuille", comment: "Crypto, barrière"),
                   phrase: filtre ? String(localized: "Si une copie prend sa place, Vigyl coupe son accès à internet et te prévient.", comment: "Crypto, barrière")
                                  : String(localized: "Si une copie prend sa place, Vigyl te prévient. Pour qu'il coupe aussi son accès à internet, active le filtre dans Réseau.", comment: "Crypto, barrière"),
                   état: douteuses > 0 ? String(localized: "À regarder", comment: "Crypto, pastille")
                       : apps.isEmpty ? String(localized: "Aucune sur ce Mac", comment: "Crypto, barrière") : String(localized: "Surveillée", comment: "Crypto, barrière"),
                   couleur: douteuses > 0 ? Thème.rouge : apps.isEmpty ? Thème.texteTertiaire : filtre ? Thème.vert : Thème.orange),
            Entrée(id: 1, symbole: "puzzlepiece.extension", titre: String(localized: "L'extension du navigateur", comment: "Crypto, barrière"),
                   phrase: String(localized: "Si une fausse extension imite MetaMask ou un autre portefeuille connu, Vigyl te prévient.", comment: "Crypto, barrière"),
                   état: alarmes > 0 ? String(localized: "À regarder", comment: "Crypto, pastille")
                       : refusé ? String(localized: "Vérification désactivée", comment: "Crypto, navigateur")
                       : lues.isEmpty ? String(localized: "Aucune sur ce Mac", comment: "Crypto, barrière") : String(localized: "Surveillée", comment: "Crypto, barrière"),
                   couleur: alarmes > 0 ? Thème.rouge : refusé ? Thème.orange : lues.isEmpty ? Thème.texteTertiaire : Thème.vert),
            Entrée(id: 2, symbole: "doc.on.clipboard", titre: String(localized: "L'adresse que tu copies", comment: "Crypto, barrière"),
                   phrase: String(localized: "Si une autre adresse la remplace juste après ta copie, Vigyl vide le presse-papiers et te prévient.", comment: "Crypto, barrière"),
                   état: écoute ? String(localized: "Surveillée", comment: "Crypto, barrière") : String(localized: "Aveugle", comment: "État d'un capteur"),
                   couleur: écoute ? Thème.vert : Thème.texteTertiaire),
        ]
    }

    var body: some View {
        let e = entrées
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .center, spacing: 36) {
                dessin(e)
                VStack(alignment: .leading, spacing: 20) { ForEach(e) { ligne($0) } }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                note("lock", String(localized: "Vigyl n'ouvre jamais ton coffre et ne te demandera jamais ta phrase de récupération.", comment: "Crypto, barrière"))
                note("eye.slash", String(localized: "Ce que la barrière ne voit pas encore : un programme qui lit le dossier d'un portefeuille.", comment: "Crypto, barrière"))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceDeCarte(rayon: 18)
    }

    /// Le champ : un disque à peine teinté, son bord en pointillés, les portefeuilles au centre, une entrée à chaque tiers.
    private func dessin(_ e: [Entrée]) -> some View {
        // 208 points, rayon 84 : les trois entrées de 40 points tiennent dessus sans toucher le centre.
        let côté = 208.0, rayon = 84.0
        let teinte = e.contains { $0.couleur == Thème.rouge } ? Thème.rouge : Thème.bleu
        let icônes = coffre.apps.filter { !$0.navigateur }.prefix(2)
        return ZStack {
            Circle().fill(RadialGradient(colors: [teinte.opacity(0.02), teinte.opacity(0.16)], center: .center, startRadius: 24, endRadius: rayon)).frame(width: rayon * 2, height: rayon * 2)
            Circle().strokeBorder(teinte.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 6])).frame(width: rayon * 2, height: rayon * 2)
            AuCentre(chemins: icônes.map(\.chemin))
            ForEach(e) { x in
                let angle = Angle.degrees(-90 + Double(x.id) * 120).radians
                Image(systemName: x.symbole).font(.system(size: 16, weight: .medium)).foregroundStyle(x.couleur)
                    .frame(width: 40, height: 40)
                    .background { ZStack { Circle().fill(Thème.carte); Circle().fill(x.couleur.opacity(0.14)); Circle().strokeBorder(x.couleur.opacity(0.5), lineWidth: 1) } }
                    .offset(x: cos(angle) * rayon, y: sin(angle) * rayon)
            }
        }
        .frame(width: côté, height: côté)
        .accessibilityHidden(true)
    }

    /// À part : la carte se redessine à chaque passage du capteur, les icônes ne se relisent que si les apps changent.
    private struct AuCentre: View {
        let chemins: [String]
        var body: some View {
            let là = chemins.filter { FileManager.default.fileExists(atPath: $0) }
            HStack(spacing: -10) {
                if là.isEmpty {
                    Image(systemName: "bitcoinsign.circle.fill").font(.system(size: 54)).foregroundStyle(Thème.texteSecondaire)
                } else {
                    ForEach(là, id: \.self) { Image(nsImage: NSWorkspace.shared.icon(forFile: $0)).resizable().frame(width: 52, height: 52) }
                }
            }
        }
    }

    private func ligne(_ x: Entrée) -> some View {
        HStack(alignment: .top, spacing: 14) {
            CarréTeinté(symbole: x.symbole, couleur: x.couleur, côté: 36)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(x.titre).font(.system(size: Taille.phrase, weight: .semibold)).foregroundStyle(Thème.texte)
                    PointDÉtat(texte: x.état, couleur: x.couleur)
                }
                Text(x.phrase).font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ symbole: String, _ texte: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbole).font(.system(size: 13)).foregroundStyle(Thème.texteTertiaire).frame(width: 18)
            Text(texte).font(.system(size: Taille.secondaire)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        }
    }
}
