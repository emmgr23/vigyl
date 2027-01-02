//  VueJournalDuDisque.swift
//  Vigyl

import AppKit
import Charts
import SwiftUI

/// « Toujours là », « Effacé depuis » : la première question devant une ligne d'historique. Jamais en vert :
/// le vert dit « tu peux l'effacer » dans la liste à nettoyer, et ceci n'est pas un avis.
struct PastilleDÉtat: View {
    let état: LieuxDuDisque.État
    /// Un téléchargement absent de son dossier a pu être rangé ailleurs : Vigyl ne dit pas « effacé ».
    var déplacé = false

    var body: some View {
        Label { Text(texte) } icon: { Image(systemName: symbole).font(.system(size: 9.5, weight: .bold)) }
            .labelStyle(.titleAndIcon).font(.system(size: 11, weight: .semibold)).foregroundStyle(couleur)
            .padding(.horizontal, 8).padding(.vertical, 2.5)
            .background(couleur.opacity(0.14), in: .capsule).fixedSize()
    }
    private var texte: String {
        switch état {
        case .là: String(localized: "Toujours là", comment: "Historique du disque, état d'une ligne")
        case .enPartie: String(localized: "En partie effacé", comment: "Historique du disque, état d'une ligne")
        case .corbeille: String(localized: "Dans la corbeille", comment: "Historique du disque, état d'une ligne")
        case .parti: déplacé ? String(localized: "Effacé ou déplacé depuis", comment: "Historique du disque, état d'une ligne") : String(localized: "Effacé depuis", comment: "Historique du disque, état d'une ligne")
        }
    }
    private var symbole: String {
        switch état {
        case .là: "internaldrive"
        case .enPartie: "circle.lefthalf.filled"
        case .corbeille: "trash"
        case .parti: "xmark"
        }
    }
    private var couleur: Color {
        switch état {
        case .là: Thème.bleu
        case .enPartie, .corbeille: Thème.ambre
        case .parti: Thème.texteSecondaire
        }
    }
}

struct SectionDuJournal: View {
    private var j: JournalDuDisque { .partagé }
    private var n: Nettoyage { .partagé }

    @State private var jours = 7
    @State private var repliée = false
    @State private var tout = false
    @State private var survol: Date?
    /// Ce qui est encore sur le Mac, ligne par ligne. Lu hors de l'écran.
    @State private var états: [UUID: LieuxDuDisque.État] = [:]

    private static let parJour = 4
    private static let joursMontrés = 3
    @State private var joursEntiers: Set<Date> = []

    private var début: Date { Date().addingTimeInterval(-Double(jours) * 86_400) }
    private var écritures: [ÉcritureDuDisque] { j.écritures.filter { $0.fin >= début }.sorted { ($0.fin, $0.octets) > ($1.fin, $1.octets) } }

    var body: some View {
        let l = écritures
        let ajouté = l.filter { $0.octets > 0 }.reduce(UInt64(0)) { $0 + UInt64(BilanDuDisque.réel($1, j.seuls)) }, effacé = l.filter { $0.octets < 0 }.reduce(UInt64(0)) { $0 + UInt64(-$1.octets) }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                CarréTeinté(symbole: "clock.arrow.circlepath", couleur: Thème.bleu, côté: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Historique du disque").font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                    Text("Tout ce qui s'est ajouté sur ton Mac, jour par jour : téléchargements, installations, fichiers créés par tes apps. Ce n'est pas une liste à nettoyer. Une partie a pu être effacée depuis, et chaque ligne te le dit.")
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                Button { withAnimation(.snappy) { repliée.toggle() } } label: {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).rotationEffect(.degrees(repliée ? -90 : 0))
                        .foregroundStyle(Thème.texteTertiaire).frame(width: 22, height: 22).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel(repliée ? Text("Déplier") : Text("Replier"))
            }
            if !repliée {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 12) {
                        Text(bilan(ajouté, effacé)).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Thème.texte).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Picker("", selection: $jours) {
                            Text("24 h").tag(1); Text("7 jours").tag(7); Text("30 jours").tag(30); Text("90 jours").tag(90)
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize().controlSize(.small)
                    }
                    .padding(16)
                    LiseréDeLigne(retrait: 0)
                    courbe.padding(16).repère("menage.historique")
                    LiseréDeLigne(retrait: 0)
                    écrit
                }
                .surfaceDeCarte(rayon: 12)
                HStack(spacing: 12) {
                    Text("Vigyl note les dossiers qui grossissent, sans ouvrir un seul fichier, et rien ne quitte ce Mac.")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Picker("Me prévenir si je perds", selection: Bindable(j).seuilDAlerte) {
                        ForEach(JournalDuDisque.seuils, id: \.self) { s in
                            Text(s == 0 ? String(localized: "Jamais", comment: "Journal du disque, seuil de l'alerte") : String(localized: "\(s) Go en un jour", comment: "Journal du disque, seuil de l'alerte")).tag(s)
                        }
                    }
                    .fixedSize()
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).controlSize(.small)
                        .repère("menage.prevenir")
                }
            }
        }
        .task(id: l) {
            #if DEBUG
            if let f = j.étatsFictifs { états = f; return }
            #endif
            let tous = j.écritures
            états = await Task.detached(priority: .userInitiated) {
                let swap = SuiviDuDisque.swap()
                return Dictionary(l.map { e in (e.id, LieuxDuDisque.état(e, après: tous.filter { $0.lieu == e.lieu && $0.fin > e.fin }, swap: swap)) }, uniquingKeysWith: { a, _ in a })
            }.value
        }
    }

    /// Le total, dans une phrase : « 88,35 Go » seul en haut à droite ne disait pas de quoi.
    private func bilan(_ ajouté: UInt64, _ effacé: UInt64) -> String {
        let a = Octets.lisible(Int(clamping: ajouté)), e = Octets.lisible(Int(clamping: effacé))
        let début = jours == 1 ? String(localized: "En 24 heures, \(a) se sont ajoutés", comment: "Historique du disque, bilan ; une taille")
                               : String(localized: "En \(jours) jours, \(a) se sont ajoutés", comment: "Historique du disque, bilan ; un nombre de jours et une taille")
        return effacé == 0 ? début + "." : début + String(localized: " et \(e) ont été effacés.", comment: "Historique du disque, fin du bilan ; une taille")
    }

    // MARK: La courbe

    @ViewBuilder private var courbe: some View {
        let p = j.points.filter { $0.date >= début }
        if let panne = j.panne {
            Label(String(localized: "Le journal du disque ne peut pas s'écrire : \(panne)", comment: "Journal du disque, panne"), systemImage: "exclamationmark.triangle")
                .font(.system(size: 12.5)).foregroundStyle(Thème.orange)
        } else if let a = j.avance {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text(a.1 == 0 ? String(localized: "Premier relevé de ton disque…", comment: "Journal du disque")
                              : String(localized: "Premier relevé de ton disque, \(a.0) dossiers sur \(a.1)", comment: "Journal du disque"))
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte)
            }
        } else if p.count < 2 {
            Label("La courbe de ta place libre s'affichera ici. Vigyl vient de commencer à la noter.", systemImage: "chart.xyaxis.line")
                .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
        } else {
            let bas = p.map(\.libre).min() ?? 0, haut = p.map(\.libre).max() ?? 1
            // 2 Go de marge au moins : une courbe presque plate ne doit pas ressembler à une falaise.
            let marge = max(Int64(2_000_000_000), (haut - bas) / 6)
            let vu = survol.flatMap { s in p.min { abs($0.date.timeIntervalSince(s)) < abs($1.date.timeIntervalSince(s)) } } ?? p[p.count - 1]
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(Octets.lisible(Int(clamping: vu.libre))).font(.system(size: 20, weight: .semibold).monospacedDigit()).foregroundStyle(Thème.texte)
                    Text(survol == nil ? String(localized: "libres maintenant", comment: "Journal du disque, sous la place libre")
                                       : vu.date.formatted(.dateTime.weekday(.wide).day().month().hour().minute().locale(Langue.locale)))
                        .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire)
                    Spacer(minLength: 8)
                    let écart = p[p.count - 1].libre - p[0].libre
                    Text(écart < 0 ? String(localized: "\(Octets.lisible(Int(clamping: -écart))) de moins", comment: "Journal du disque, écart sur la période")
                                   : String(localized: "\(Octets.lisible(Int(clamping: écart))) de plus", comment: "Journal du disque, écart sur la période"))
                        .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(écart < 0 ? Thème.ambre : Thème.vert)
                }
                Chart {
                    ForEach(p) { x in
                        AreaMark(x: .value("Date", x.date), yStart: .value("Bas", bas - marge), yEnd: .value("Libre", x.libre))
                            .foregroundStyle(LinearGradient(colors: [Thème.bleu.opacity(0.28), Thème.bleu.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Date", x.date), y: .value("Libre", x.libre)).foregroundStyle(Thème.bleu).lineStyle(.init(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                    .interpolationMethod(.monotone)
                    if survol != nil {
                        RuleMark(x: .value("Date", vu.date)).foregroundStyle(Thème.liseréFort)
                        PointMark(x: .value("Date", vu.date), y: .value("Libre", vu.libre)).foregroundStyle(Thème.bleu).symbolSize(50)
                    }
                }
                .chartYScale(domain: (bas - marge)...(haut + marge))
                .chartYAxis { AxisMarks(position: .trailing, values: repères(bas - marge, haut + marge)) { v in
                    AxisGridLine().foregroundStyle(Thème.liseré)
                    AxisValueLabel { if let o = v.as(Int64.self) { Text(Octets.lisible(Int(clamping: o))).font(.system(size: 10.5)).foregroundStyle(Thème.texteTertiaire) } }
                } }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) { _ in AxisValueLabel().font(.system(size: 10.5)).foregroundStyle(Thème.texteTertiaire) } }
                .chartXSelection(value: $survol)
                .frame(height: 130)
                // 5 Go : en dessous, l'écart ne change pas une décision.
                if let b = vu.brut, vu.libre - b >= 5_000_000_000 {
                    Text("Dont \(Octets.lisible(Int(clamping: vu.libre - b))) que macOS pense pouvoir effacer tout seul. Cette part peut changer d'un coup, sans qu'un fichier arrive.")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// Des gigaoctets ronds, 2 à 4 repères : « 186,26 Go » sur un axe ne dit rien.
    private func repères(_ a: Int64, _ b: Int64) -> [Int64] {
        let go = Int64(1_000_000_000)
        let pas = [1, 2, 5, 10, 20, 50, 100, 200, 500, 1_000].map { Int64($0) * go }.first { (b - a) / $0 <= 4 } ?? 2_000 * go
        return Array(stride(from: (a / pas + 1) * pas, to: b, by: Int(pas)))
    }

    // MARK: Ce qui s'est écrit

    @ViewBuilder private var écrit: some View {
        let l = écritures
        if l.isEmpty {
            rien(String(localized: "Rien de plus de 50 Mo sur cette période.", comment: "Journal du disque, liste vide"))
        } else {
            let groupes = Dictionary(grouping: l) { Calendar.current.startOfDay(for: $0.fin.addingTimeInterval(-1)) }.sorted { $0.key > $1.key }
            LazyVStack(alignment: .leading, spacing: 0) {
                // DIT UNE FOIS, et plus sur chaque ligne.
                if let d = j.suiviDepuis, l.contains(where: { $0.origine == .dates }) {
                    Label(String(localized: "Vigyl suit ton disque depuis le \(d.formatted(.dateTime.day().month(.wide).hour().minute().locale(Langue.locale))). Avant, il retrouve ce qui est encore là d'après la date des fichiers : ce qui avait déjà été effacé n'y est pas.", comment: "Historique du disque, note ; une date"), systemImage: "info.circle")
                        .font(.system(size: 12)).foregroundStyle(Thème.texteTertiaire).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 12).padding(.top, 12)
                }
                ForEach(tout ? groupes : Array(groupes.prefix(Self.joursMontrés)), id: \.key) { jour, écrites in
                    let lignes = écrites.sorted { abs($0.octets) > abs($1.octets) }
                    let entier = joursEntiers.contains(jour)
                    enTêteDuJour(jour, lignes)
                    ForEach(entier ? lignes : Array(lignes.prefix(Self.parJour))) { e in ligne(e); LiseréDeLigne(retrait: 52) }
                    if lignes.count > Self.parJour {
                        BoutonDuReste(nombre: lignes.count - Self.parJour, octets: lignes.dropFirst(Self.parJour).reduce(0) { $0 + UInt64(max(0, $1.octets)) },
                                      tout: Binding(get: { joursEntiers.contains(jour) }, set: { if $0 { joursEntiers.insert(jour) } else { joursEntiers.remove(jour) } }))
                    }
                }
                if groupes.count > Self.joursMontrés {
                    LiseréDeLigne(retrait: 0)
                    Button { withAnimation(.snappy) { tout.toggle() } } label: {
                        Text(tout ? String(localized: "Moins", comment: "Bouton de la carte des applications") : String(localized: "\(groupes.count - Self.joursMontrés) jours de plus", comment: "Journal du disque, bouton ; accordé au pluriel par le catalogue"))
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(Thème.bleu).frame(maxWidth: .infinity).padding(.vertical, 9).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func enTêteDuJour(_ jour: Date, _ l: [ÉcritureDuDisque]) -> some View {
        let pris = l.filter { $0.octets > 0 }.reduce(Int64(0)) { $0 + BilanDuDisque.réel($1, j.seuls) }, rendu = l.filter { $0.octets < 0 }.reduce(0) { $0 - $1.octets }
        return HStack(spacing: 10) {
            Text(titre(jour)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(Thème.texte)
            Spacer(minLength: 8)
            if rendu > 0 { Text(String(localized: "\(Octets.lisible(Int(clamping: rendu))) effacés", comment: "Journal du disque, total d'un jour")).foregroundStyle(Thème.vert) }
            if pris > 0 { Text(String(localized: "\(Octets.lisible(Int(clamping: pris))) ajoutés", comment: "Journal du disque, total d'un jour")).foregroundStyle(Thème.ambre) }
        }
        .font(.system(size: 12.5, weight: .medium).monospacedDigit())
        .padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 6)
    }

    private func titre(_ jour: Date) -> String {
        if Calendar.current.isDateInToday(jour) { return String(localized: "Aujourd'hui", comment: "Journal du disque, un jour") }
        if Calendar.current.isDateInYesterday(jour) { return String(localized: "Hier", comment: "Journal du disque, un jour") }
        return Langue.jour(jour)
    }

    private func ligne(_ e: ÉcritureDuDisque) -> some View {
        let nom = LieuxDuDisque.nom(e.lieu), chemin = (LieuxDuDisque.court(e.lieu) as NSString).expandingTildeInPath
        let état = états[e.id], parti = état == .parti && e.octets > 0
        return HStack(alignment: .top, spacing: 12) {
            CarréTeinté(symbole: e.octets < 0 ? "minus" : symbole(nom.genre), couleur: e.octets < 0 ? Thème.vert : parti ? Thème.texteSecondaire : teinte(nom.genre), côté: 28)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(LieuxDuDisque.phrase(e)).font(.system(size: 13, weight: .medium)).foregroundStyle(parti ? Thème.texteSecondaire : Thème.texte).lineLimit(1).truncationMode(.middle)
                    if let état, e.octets > 0 { PastilleDÉtat(état: état) }
                }
                Label { Text(quand(e)) } icon: { Image(systemName: "clock").font(.system(size: 10.5, weight: .semibold)) }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Thème.ambre)
                if e.octets >= SuiviDuDisque.grosse, let s = j.seuls[e.lieu], Int64(clamping: s) * 2 < e.octets, !parti {
                    Text("Surtout des copies qui partagent la place des originaux : l'effacer rendrait \(Octets.lisible(Int(clamping: s))) environ.").font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
                }
                if let p = nom.précision, p != "Xcode", e.octets > 0 { Text(p).font(.system(size: 12)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text((e.octets < 0 ? "-" : "+") + Octets.lisible(Int(clamping: abs(e.octets))))
                .font(.system(size: 13, weight: .semibold).monospacedDigit()).foregroundStyle(e.octets < 0 ? Thème.vert : parti ? Thème.texteSecondaire : Thème.texte).padding(.top, 4)
            // Rien à ouvrir quand ce n'est plus là.
            if e.lieu != LieuxDuDisque.swap, e.octets > 0, !parti { GestesDeLigne(chemin: e.nouveaux.count == 1 && FileManager.default.fileExists(atPath: e.nouveaux[0].chemin) ? e.nouveaux[0].chemin : chemin) }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .help(e.lieu == LieuxDuDisque.swap ? "" : ([chemin] + e.nouveaux.map { ($0.chemin as NSString).lastPathComponent + ", " + Octets.lisible(Int(clamping: $0.octets)) }).joined(separator: "\n"))
    }

    private func quand(_ e: ÉcritureDuDisque) -> String {
        let f = Date.FormatStyle.dateTime.hour().minute().locale(Langue.locale)
        let a = e.début.formatted(f), z = e.fin.formatted(f)
        switch e.origine {
        // 20 minutes : en dessous, c'est « à 10:42 » ; au dessus, l'intervalle dit plus vrai.
        case .vue: return e.fin.timeIntervalSince(e.début) < 1_200 ? String(localized: "Vers \(z)", comment: "Journal du disque, heure") : String(localized: "Entre \(a) et \(z)", comment: "Journal du disque, heures")
        case .absence: return String(localized: "Pendant que Vigyl était fermé, avant \(z)", comment: "Journal du disque, heure")
        case .dates:
            if e.lieu == LieuxDuDisque.swap { return String(localized: "Depuis le démarrage du Mac", comment: "Journal du disque, heure") }
            // 12 heures : au delà, deux heures de début et de fin ne disent plus rien (« entre minuit et minuit »).
            if e.fin.timeIntervalSince(e.début) >= 43_200 { return String(localized: "Dans la journée", comment: "Journal du disque, heure") }
            return String(localized: "Entre \(a) et \(z)", comment: "Journal du disque, heures")
        }
    }

    private func rien(_ t: String) -> some View {
        Text(t).font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire).frame(maxWidth: .infinity, alignment: .leading).padding(14)
    }

    private func symbole(_ g: LieuxDuDisque.Genre) -> String {
        switch g {
        case .xcode: "hammer"
        case .appareil, .simulateur: "iphone"
        case .cache: "archivebox"
        case .données: "cylinder.split.1x2"
        case .app: "square.grid.2x2"
        case .corbeille: "trash"
        case .àEmm: "folder"
        case .système: "gearshape"
        case .mémoire: "memorychip"
        }
    }
    private func teinte(_ g: LieuxDuDisque.Genre) -> Color {
        switch g {
        case .xcode, .appareil, .simulateur: Thème.violet
        case .cache, .données: Thème.bleu
        case .app: Thème.sarcelle
        case .corbeille, .àEmm: Thème.ambre
        case .système: Thème.texteSecondaire
        case .mémoire: Thème.orange
        }
    }
}
