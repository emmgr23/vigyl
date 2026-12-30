//  FeuilleConnexion.swift
//  Vigyl

import SwiftUI

struct FeuilleConnexion: View {
    @Environment(MagasinConnexions.self) private var magasin
    @Environment(\.dismiss) private var ferme

    /// La connexion en cours d'édition. En création, elle est neuve et `estNouvelle` est vrai.
    @State private var connexion: ConnexionIA
    private let estNouvelle: Bool

    @State private var clé = ""
    @State private var cléVisible = true
    @State private var erreur: String?
    @State private var modèles: [String] = []
    @State private var chargementModèles = false
    @State private var erreurModèles: String?
    /// Ce que le trousseau a rendu à l'ouverture. Affiché tel quel : « la clé a disparu » venait
    /// d'un champ vide qui ne disait pas s'il n'y avait pas de clé ou si on n'avait pas su la lire.
    @State private var étatClé: String?
    @State private var plafondTexte = ""
    @State private var prixEntréeTexte = ""
    @State private var prixSortieTexte = ""
    @State private var prixCacheTexte = ""

    init(connexion: ConnexionIA, estNouvelle: Bool) {
        _connexion = State(initialValue: connexion)
        self.estNouvelle = estNouvelle
        _plafondTexte = State(initialValue: connexion.plafondJournalier.map(String.init) ?? "")
        _prixEntréeTexte = State(initialValue: connexion.prixEntrée.map { String($0) } ?? "")
        _prixSortieTexte = State(initialValue: connexion.prixSortie.map { String($0) } ?? "")
        _prixCacheTexte = State(initialValue: connexion.prixEntréeEnCache.map { String($0) } ?? "")
    }

    private var cléDéjàEnregistrée: Bool {
        !estNouvelle && connexion.besoinDeClé && TrousseauIA.clePresente(pour: connexion.id)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(estNouvelle ? String(localized: "Nouvelle connexion", comment: "Texte de Vigyl") : connexion.nom)
                .font(.title2.weight(.semibold))
                .padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 12)

            Form {
                Section("Connexion") {
                    TextField("Nom", text: $connexion.nom)
                    TextField("Adresse de l'API", text: $connexion.urlAPI)
                        .textContentType(.URL)
                    if connexion.besoinDeClé {
                        HStack(spacing: 6) {
                            let invite = cléDéjàEnregistrée ? String(localized: "Clé enregistrée, laisse vide pour la garder", comment: "Texte de Vigyl") : String(localized: "Clé d'API", comment: "Texte de Vigyl")
                            if cléVisible {
                                TextField(invite, text: $clé).textFieldStyle(.plain)
                            } else {
                                SecureField(invite, text: $clé)
                            }
                            Button {
                                cléVisible.toggle()
                            } label: {
                                Image(systemName: cléVisible ? "eye" : "eye.slash")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help(cléVisible ? String(localized: "Masquer la clé", comment: "Texte de Vigyl") : String(localized: "Afficher la clé", comment: "Texte de Vigyl"))
                        }
                        if let page = connexion.fournisseur.pageDesClés, clé.isEmpty, !cléDéjàEnregistrée {
                            Link(destination: page) { Label("Créer une clé \(connexion.fournisseur.nom)", systemImage: "arrow.up.right.square") }
                                .font(.callout).help(page.absoluteString)
                        }
                        if let étatClé {
                            Text(étatClé).font(.caption).foregroundStyle(.secondary)
                        }
                        Text("La clé part dans le trousseau de macOS, sous « \(TrousseauIA.service) ». Elle n'est écrite dans aucun fichier de Vigyl.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Label("Modèle local : aucune clé, et rien ne sort de ton Mac.", systemImage: "desktopcomputer")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                }

                Section("Modèle") {
                    HStack {
                        Button {
                            chargeLesModèles()
                        } label: {
                            if chargementModèles {
                                HStack(spacing: 6) {
                                    ProgressView().controlSize(.small)
                                    Text("Chargement…")
                                }
                            } else {
                                Label(modèles.isEmpty ? String(localized: "Charger la liste des modèles", comment: "Texte de Vigyl") : String(localized: "Recharger la liste", comment: "Texte de Vigyl"),
                                      systemImage: "arrow.clockwise")
                            }
                        }
                        .buttonStyle(.glass)
                        .disabled(chargementModèles || connexion.urlAPI.trimmingCharacters(in: .whitespaces).isEmpty)
                        Spacer()
                        if !modèles.isEmpty {
                            Text("\(modèles.count) modèles").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Text("Ce bouton est le SEUL appel réseau de cette fenêtre. Il demande « GET \(adresseListe) » et envoie ta clé à cet hôte, parce que c'est ce qu'exige une liste de modèles. Il ne lit rien de ta machine.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let e = erreurModèles {
                        Label(e, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !modèles.isEmpty {
                        Picker("Modèle disponible", selection: $connexion.modèle) {
                            ForEach(optionsModèles, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                        Picker("Modèle rapide", selection: $connexion.modèleRapide) {
                            Text("Le même que le principal").tag("")
                            ForEach(modèles, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.menu)
                    }
                    TextField("Nom du modèle", text: $connexion.modèle)
                    TextField("Modèle rapide (vide = le même)", text: $connexion.modèleRapide)
                    Text("Le modèle rapide sert aux passes de service : trier, résumer, vérifier qu'une action annoncée a bien eu lieu. Elles tournent à température zéro et n'ont jamais eu besoin du gros modèle.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Appeler les outils en texte clair", isOn: $connexion.outilsEnTexteClair)
                    Text("Pour les modèles qui n'appellent pas d'outil nativement, ou qui le font mal.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Plafond journalier") {
                    TextField("Nombre de requêtes par jour, vide = aucun", text: $plafondTexte)
                    Text("C'est une garde de dépense, pas une garde de sécurité. Au-delà du plafond, Vigyl n'appelle plus et le dit ; il ne détecte pas moins pour autant.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !connexion.fournisseur.estLocal {
                    Section("Tarifs, par million de jetons") {
                        TextField("Entrée", text: $prixEntréeTexte)
                        TextField("Sortie", text: $prixSortieTexte)
                        TextField("Entrée en cache", text: $prixCacheTexte)
                        Text("Laissés vides, le prix est inconnu et Vigyl n'affiche AUCUN coût pour cette connexion. Un prix inventé serait un chiffre inventé. Le cache laissé vide est estimé au dixième du prix d'entrée, ce qui est le taux habituel, et l'estimation est signalée.")
                            .font(.caption).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let erreur {
                    Section {
                        Label(erreur, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red).font(.callout)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                // Le bouton éteint dit pourquoi. Avant, une connexion se créait sans clé ni modèle, et ne répondait jamais.
                if !manque.isEmpty {
                    Text("Il manque : \(manque.formatted(.list(type: .and)))").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button("Annuler") { ferme() }
                    .buttonStyle(.glass)
                Button(estNouvelle ? "Créer" : "Enregistrer") { enregistre() }
                    .buttonStyle(.glassProminent)
                    .disabled(!manque.isEmpty)
            }
            .padding(20)
        }
        .frame(width: 560, height: 620)
        .onAppear { relitLaClé() }
    }

    private var manque: [String] {
        func vide(_ t: String) -> Bool { t.trimmingCharacters(in: .whitespaces).isEmpty }
        var l: [String] = []
        if vide(connexion.nom) { l.append(String(localized: "le nom", comment: "Ce qui manque à une connexion, dans une liste")) }
        if vide(connexion.urlAPI) { l.append(String(localized: "l'adresse", comment: "Ce qui manque à une connexion, dans une liste")) }
        // Une ancienne connexion incomplète reste modifiable, un champ à la fois.
        if estNouvelle, connexion.besoinDeClé, vide(clé) { l.append(String(localized: "la clé", comment: "Ce qui manque à une connexion, dans une liste")) }
        if estNouvelle, vide(connexion.modèle) { l.append(String(localized: "le modèle", comment: "Ce qui manque à une connexion, dans une liste")) }
        return l
    }

    private func relitLaClé() {
        guard !estNouvelle, connexion.besoinDeClé, clé.isEmpty else { return }
        if let k = TrousseauIA.clé(pour: connexion.id), !k.isEmpty {
            clé = k
            étatClé = String(localized: "Clé relue depuis le trousseau.", comment: "Texte de Vigyl")
        } else {
            étatClé = String(localized: "Aucune clé dans le trousseau pour cette connexion.", comment: "Texte de Vigyl")
        }
    }

    /// L'adresse exacte que le bouton appellera, affichée avant qu'on clique dessus.
    private var adresseListe: String {
        var b = connexion.urlAPI.trimmingCharacters(in: .whitespaces)
        while b.hasSuffix("/") { b.removeLast() }
        return b.isEmpty ? "…/models" : b + "/models"
    }

    /// La liste proposée contient toujours le modèle déjà saisi, sinon le menu s'afficherait vide
    /// alors qu'une valeur est bien enregistrée.
    private var optionsModèles: [String] {
        let m = connexion.modèle.trimmingCharacters(in: .whitespaces)
        if m.isEmpty || modèles.contains(m) { return modèles }
        return [m] + modèles
    }

    private func chargeLesModèles() {
        erreurModèles = nil
        chargementModèles = true
        let base = connexion.urlAPI
        let fournisseur = connexion.fournisseur
        let cléUtilisée = clé.isEmpty ? (TrousseauIA.clé(pour: connexion.id) ?? "") : clé
        Task {
            do {
                let liste = try await ChargeurModèles.liste(base: base, fournisseur: fournisseur, clé: cléUtilisée)
                modèles = liste
                if connexion.modèle.isEmpty, let premier = liste.first { connexion.modèle = premier }
                magasin.note(String(localized: "liste des modèles : \(liste.count) rendus par \(URL(string: base)?.host ?? String(localized: "hôte illisible"))", comment: "Texte de Vigyl"))
            } catch {
                modèles = []
                erreurModèles = error.localizedDescription
                magasin.note(String(localized: "liste des modèles ÉCHOUÉE sur \(URL(string: base)?.host ?? String(localized: "hôte illisible")) : \(error.localizedDescription)", comment: "Texte de Vigyl"))
            }
            chargementModèles = false
        }
    }

    private func enregistre() {
        var c = connexion
        c.nom = c.nom.trimmingCharacters(in: .whitespaces)
        c.urlAPI = c.urlAPI.trimmingCharacters(in: .whitespaces)
        c.plafondJournalier = Int(plafondTexte.trimmingCharacters(in: .whitespaces))
        c.prixEntrée = nombre(prixEntréeTexte)
        c.prixSortie = nombre(prixSortieTexte)
        c.prixEntréeEnCache = nombre(prixCacheTexte)
        do {
            if estNouvelle {
                try magasin.ajoute(c, clé: clé)
                // LA PREMIÈRE S'ALLUME SEULE : créer puis chercher « Connecter » sur une autre carte, personne ne le devine. Rien
                // ne part pour autant : un modèle ne reçoit que ce qu'on lui envoie d'un clic (D12).
                if magasin.connexionsActives.isEmpty { magasin.bascule(c) }
            } else {
                try magasin.modifie(c, clé: clé.isEmpty ? nil : clé)
            }
            ferme()
        } catch {
            erreur = error.localizedDescription
        }
    }

    private func nombre(_ texte: String) -> Double? {
        let t = texte.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard !t.isEmpty else { return nil }
        return Double(t)
    }
}
