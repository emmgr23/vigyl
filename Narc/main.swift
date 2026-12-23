//  main.swift
//  Narc
//
//  Une app extension est lancée par le système, qui trouve sa classe principale dans
//  l'Info.plist. Une EXTENSION SYSTÈME est un vrai exécutable : elle a un point d'entrée,
//  et c'est à elle de dire au système qu'elle est un fournisseur NetworkExtension.
//  Sans ce fichier, l'édition de liens échoue sur « Undefined symbol: _main ».

import Foundation
import NetworkExtension

// Enregistre les classes déclarées sous NEProviderClasses dans l'Info.plist.
// À partir de là, c'est le système qui instancie FiltreNarc quand il en a besoin.
autoreleasepool {
    NEProvider.startSystemExtensionMode()
}

// L'extension n'a pas de boucle d'événements à elle : dispatchMain() rend la main
// à GCD et ne revient jamais. C'est le motif de l'exemple SimpleFirewall d'Apple.
dispatchMain()
