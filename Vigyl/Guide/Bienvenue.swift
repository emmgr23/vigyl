//  Bienvenue.swift
//  Vigyl
//
//  AUCUNE FENÊTRE DE macOS AVANT LE DEUXIÈME ÉCRAN. Les capteurs attendent qu'il soit passé : c'est leur première lecture de
//  Téléchargements, Bureau et Documents qui fait poser ses questions à macOS, et la page vient de dire pourquoi.

import Observation
import SwiftUI

@MainActor @Observable final class Bienvenue {
    static let partagé = Bienvenue()
    static let nombre = 5

    /// L'écran affiché, nil quand elle est fermée.
    var écran: Int?
    /// Les capteurs peuvent partir : l'écran des autorisations est passé, ou l'accueil déjà vu.
    private(set) var capteursLibres: Bool

    private static let clé = "bienvenue.vue"

    private init() {
        // Un Vigyl déjà là avant le guide n'est pas un premier lancement : son journal existe.
        let journal = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Vigyl/Journal").path
        let vue = UserDefaults.standard.bool(forKey: Self.clé) || !((try? FileManager.default.contentsOfDirectory(atPath: journal)) ?? []).isEmpty
        écran = vue ? nil : 0
        capteursLibres = vue
    }

    func avance() {
        guard let é = écran else { return }
        if é >= 1 { capteursLibres = true }
        if é + 1 < Self.nombre { écran = é + 1 } else { ferme() }
    }
    func recule() { if let é = écran, é > 0 { écran = é - 1 } }

    /// Passer, terminer ou fermer la fenêtre : dans les trois cas, Vigyl se met au travail.
    func ferme() {
        écran = nil
        capteursLibres = true
        UserDefaults.standard.set(true, forKey: Self.clé)
    }
    func rouvre() { écran = 0 }

    #if DEBUG
    /// Le premier lancement, pour la sonde : personne n'a encore rien vu.
    func recommence() { écran = 0; capteursLibres = false }
    #endif

    /// Rend la main dès que les capteurs peuvent partir. Un quart de seconde : rien d'autre n'attend derrière.
    func attend() async {
        while !capteursLibres { do { try await Task.sleep(for: .milliseconds(250)) } catch { return } }
    }
}

struct VueBienvenue: View {
    @Environment(Vigie.self) private var vigie
    @Environment(\.accessibilityReduceMotion) private var sansMouvement
    @Bindable private var b = Bienvenue.partagé
    /// Pour les captures.
    var essai: Int? = nil

    var body: some View {
        if let é = essai ?? b.écran {
            VStack(spacing: 0) {
                Spacer(minLength: 40)
                Group {
                    switch é {
                    case 0: présentation
                    case 1: autorisations
                    case 2: œil
                    case 3: clicDroit
                    default: modèle
                    }
                }
                .frame(width: 580)
                .id(é)
                .transition(sansMouvement ? .opacity : .asymmetric(insertion: .opacity.combined(with: .offset(x: 24)), removal: .opacity))
                Spacer(minLength: 24)
                pied(é)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Thème.fenêtre)
            .ignoresSafeArea(.container, edges: .top)
            .animation(sansMouvement ? nil : .snappy(duration: 0.35), value: é)
            .contentShape(.rect)
        }
    }

    private func pied(_ é: Int) -> some View {
        ZStack {
            HStack(spacing: 7) {
                ForEach(0..<Bienvenue.nombre, id: \.self) { i in Circle().fill(i == é ? Thème.texte : Thème.texteTertiaire.opacity(0.5)).frame(width: 7, height: 7) }
            }
            .accessibilityElement().accessibilityLabel(Text("\(é + 1) sur \(Bienvenue.nombre)"))
            HStack {
                if é == 0 {
                    Button(String(localized: "Passer", comment: "Bienvenue, bouton")) { finis() }.buttonStyle(.neutre)
                } else {
                    Button(String(localized: "Retour", comment: "Bienvenue, bouton")) { b.recule() }.buttonStyle(.neutre)
                }
                Spacer()
                Button(é + 1 == Bienvenue.nombre ? String(localized: "Commencer", comment: "Bienvenue, bouton") : String(localized: "Continuer", comment: "Bienvenue, bouton")) {
                    if é + 1 == Bienvenue.nombre { finis() } else { b.avance() }
                }
                .buttonStyle(.plein).keyboardShortcut(.defaultAction)
            }
        }
        .padding(.horizontal, 28).padding(.bottom, 24)
    }

    /// Le dernier écran mène à « Que veux-tu faire ? ».
    private func finis() {
        b.ferme()
        GuideDeVigyl.partagé.page = .accueil
        vigie.rubriqueDemandée = Rubrique.guide.rawValue
    }

    private func entête(_ titre: String, _ texte: String) -> some View {
        VStack(spacing: 9) {
            Text(titre).font(.system(size: 27, weight: .semibold)).foregroundStyle(Thème.texte)
            Text(texte).font(.system(size: 15)).foregroundStyle(Thème.texteSecondaire).lineSpacing(3)
        }
        .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 480)
    }

    // MARK: 1

    private var présentation: some View {
        VStack(spacing: 0) {
            Image(systemName: "eye").font(.system(size: 31, weight: .medium)).foregroundStyle(Thème.texte).frame(width: 84, height: 84)
                .background(LueurIA(rayon: 100)).accessibilityHidden(true).padding(.bottom, 26)
            entête(String(localized: "Bienvenue dans Vigyl", comment: "Bienvenue, titre"),
                   String(localized: "Vigyl surveille ton Mac et t'explique ce qui s'y passe.", comment: "Bienvenue"))
            VStack(spacing: 0) {
                rang("eye", String(localized: "Il regarde", comment: "Bienvenue"), String(localized: "Ce qui se télécharge, ce qui se lance tout seul, et qui parle à internet.", comment: "Bienvenue"))
                LiseréDeLigne(retrait: 60)
                rang("text.bubble", String(localized: "Il explique", comment: "Bienvenue"), String(localized: "Clic droit sur une ligne pour savoir ce que c'est.", comment: "Bienvenue"))
                LiseréDeLigne(retrait: 60)
                rang("hand.raised", String(localized: "Tu décides", comment: "Bienvenue"), String(localized: "Couper une app, effacer, désactiver : c'est toujours ton clic.", comment: "Bienvenue"))
            }
            .surfaceDeCarte().padding(.top, 28)
        }
    }
    private func rang(_ symbole: String, _ titre: String, _ texte: String) -> some View {
        HStack(spacing: 14) {
            CarréTeinté(symbole: symbole, couleur: Thème.bleu, côté: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(titre).font(.system(size: 14, weight: .semibold)).foregroundStyle(Thème.texte)
                Text(texte).font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12).accessibilityElement(children: .combine)
    }

    // MARK: 2

    private var autorisations: some View {
        VStack(spacing: 0) {
            entête(String(localized: "Ce que Vigyl demande à macOS", comment: "Guide, titre"),
                   String(localized: "Tout est facultatif, et se change plus tard dans Réglages. Vigyl ne demande jamais ton mot de passe.", comment: "Bienvenue"))
            VStack(spacing: 14) {
                CarteDuDossierApplications()
                ListeDeMiseEnRoute().surfaceDeCarte()
            }
            .padding(.top, 24)
            Text("Ensuite, macOS te demandera si Vigyl peut lire Téléchargements, Bureau et Documents : c'est là qu'arrivent les fichiers qu'il vérifie.")
                .font(.system(size: 12.5)).foregroundStyle(Thème.texteSecondaire).multilineTextAlignment(.center).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 480).padding(.top, 16)
        }
    }

    // MARK: 3

    private var œil: some View {
        VStack(spacing: 0) {
            entête(String(localized: "L'œil, en haut de ton écran", comment: "Bienvenue, titre"),
                   String(localized: "C'est Vigyl. Ferme sa fenêtre, il continue de surveiller. Clique l'œil pour ouvrir son panneau.", comment: "Bienvenue"))
            HStack(spacing: 12) {
                état("eye", Thème.texte, String(localized: "Rien à signaler", comment: "Bienvenue, état de l'œil"))
                état("eye.fill", Thème.rouge, String(localized: "Quelque chose est dangereux", comment: "Bienvenue, état de l'œil"))
                état("eye", Thème.violetVif, String(localized: "Une mise à jour est prête", comment: "Bienvenue, état de l'œil"))
            }
            .padding(.top, 28)
            Button { GuideDeVigyl.partagé.faisClignoterLŒil() } label: { Text("Fais-le clignoter") }.buttonStyle(.neutre).disabled(GuideDeVigyl.partagé.œilClignote).padding(.top, 22)
            Text("Regarde en haut à droite de ton écran.").font(.system(size: 12.5)).foregroundStyle(Thème.texteTertiaire).padding(.top, 10)
        }
    }
    private func état(_ symbole: String, _ couleur: Color, _ texte: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbole).font(.system(size: 21, weight: .medium)).foregroundStyle(couleur)
                .frame(width: 76, height: 32).background(Thème.champ, in: .rect(cornerRadius: 9, style: .continuous))
            Text(texte).font(.system(size: 13, weight: .medium)).foregroundStyle(Thème.texte).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: .infinity, alignment: .top)
        }
        .padding(16).frame(maxWidth: .infinity).frame(height: 116).surfaceDeCarte(rayon: 14).accessibilityElement(children: .combine)
    }

    // MARK: 4

    private var clicDroit: some View {
        VStack(spacing: 0) {
            entête(String(localized: "Tu ne sais pas ce que c'est ?", comment: "Bienvenue, titre"),
                   String(localized: "Passe la souris sur un nom ou un chiffre : une lumière l'entoure. Clic droit, puis « Expliquer ».", comment: "Bienvenue"))
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    faux("photo", "Photos", "38 %", éclairé: false)
                    LiseréDeLigne(retrait: 52)
                    faux("gearshape.2", "mds_stores", "78 %", éclairé: true)
                    LiseréDeLigne(retrait: 52)
                    faux("safari", "Safari", "12 %", éclairé: false)
                }
                .padding(.vertical, 6).surfaceDeCarte()
                // Le menu du clic droit, dessiné : macOS ne laisse pas en ouvrir un vrai tout seul.
                HStack(spacing: 8) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .medium))
                    Text("Expliquer").font(.system(size: 13))
                }
                .foregroundStyle(.white).padding(.horizontal, 10).frame(width: 150, height: 26, alignment: .leading).background(Color(nsColor: .controlAccentColor), in: .rect(cornerRadius: 6, style: .continuous))
                .padding(5).background(Thème.relief, in: .rect(cornerRadius: 11, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Thème.liseréFort, lineWidth: 1))
                .shadow(color: .black.opacity(0.3), radius: 14, y: 6)
                .offset(x: 142, y: 80)
            }
            .padding(.top, 28).accessibilityHidden(true)
            Text("Vigyl te dit ce qu'il a mesuré, sans aucune IA.").font(.system(size: 13)).foregroundStyle(Thème.texteSecondaire).padding(.top, 40)
        }
    }
    private func faux(_ symbole: String, _ nom: String, _ valeur: String, éclairé: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbole).font(.system(size: 14)).foregroundStyle(Thème.texteSecondaire).frame(width: 24)
            Text(verbatim: nom).font(.system(size: 14, weight: .medium)).foregroundStyle(Thème.texte)
                .background { if éclairé { LueurIA(rayon: 8).padding(-6) } }
            Spacer()
            Text(verbatim: valeur).font(.system(size: 13).monospacedDigit()).foregroundStyle(Thème.texteSecondaire)
        }
        .padding(.horizontal, 16).frame(height: 46)
    }

    // MARK: 5

    private var modèle: some View {
        VStack(spacing: 0) {
            Image(systemName: "sparkles").font(.system(size: 25)).foregroundStyle(Thème.texte).frame(width: 64, height: 64)
                .background(LueurIA(rayon: 100)).accessibilityHidden(true).padding(.bottom, 22)
            entête(String(localized: "Un assistant, si tu en veux un", comment: "Bienvenue, titre"),
                   String(localized: "Avec un modèle d'IA, tu peux poser tes questions avec tes mots. Sans modèle, tout le reste de Vigyl marche pareil.", comment: "Bienvenue"))
            ChoixDeModèles().padding(.top, 24)
            Button {
                b.ferme()
                vigie.rubriqueDemandée = Rubrique.connexions.rawValue
            } label: { Text("Connecter une API") }
            .buttonStyle(.neutre).padding(.top, 20)
        }
    }
}
