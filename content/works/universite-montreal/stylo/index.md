---
title: Stylo
subtitle: Collaborer sur des articles, mémoires et thèses académiques
for: Laboratoire de recherche du Canada sur les écritures numériques
description: |
  Intégrer des fonctionnalités d'écriture collaborative en Markdown, ainsi qu'une gestion documentaire scientifique.
categories:
- édition numérique
status: ongoing
highlight-order: 3
date: 2020-02-01
via:
  - Antoine Fauchié
with:
  - Guillaume Grossetie
  - Maïtané Lenoir
problem: |
  LaTeX est le langage le plus complet pour écrire des thèses et des articles scientifiques. Il est aussi difficile à apprendre et compliqué à mettre en place.

  Les logiciels d'écriture conditionnent notre façon d'écrire et de penser un texte.

  Le texte vient rarement seul. Un article scientifique s'accompagne d'une bibliographie et de métadonnées, que les revues exigent dans des schémas précis. Il faut ensuite produire une page HTML, un PDF ou d'autres formats, ce qui demande une expertise technique.
contributions:
  - |
    **Une reprise en pair programming**. Tout le code repris à deux : front, back, tests, déploiement automatisé, sécurité de l'infrastructure. L'application ne tombe pas et ne demande que des mises à jour de sécurité.
  - |
    **Du code plus simple**. Les briques logicielles inutiles retirées, la structure clarifiée, l'interconnexion entre les briques applicatives revue.
  - |
    **Une prévisualisation paginée**. Branchée sur le module d'export moderne (Pandoc API) avec Paged.js : même rendu, quelques milliers de lignes de code en moins.
  - |
    **Un tunnel de connexion unique**. HumanID, Zotero et Hypothesis derrière une seule interface, plus claire pour les personnes et plus propre côté code.
  - |
    **Des migrations de données automatiques**. Jouées au démarrage de l'application et testées en intégration continue, sur une vraie base MongoDB.
  - |
    **Un seul éditeur de texte**. Fusion de l'éditeur solo et de l'éditeur collaboratif, pénible à maintenir et peu compris.
  - |
    **Une page d'accueil qui explique l'outil**. Conçue en ateliers avec Maïtané, au lieu d'un simple écran de connexion.
  - |
    **Du pilotage lisible**. Organisation agile, feuille de suivi budgétaire, suivi de couverture de code, réunion hebdomadaire.
resources:
  - src: screenshot.png
    title: Capture d'écran de l'écran d'écriture collaborative
    type: cover
  - src: https://www.ecrituresnumeriques.ca/fr/projets/stylo
    title: Présentation du projet
  - src: https://github.com/ecrituresNumeriques/stylo
    title: Code source
  - src: https://stylo.huma-num.fr
    title: Instance publique du service d'écriture
keywords:
- Stylo
- Huma-Num
- CNRS
- UdeM
stack:
- Node.js
- React
- JSON Schema
- Ansible
- GraphQL
- OpenId Connect
- Zotero
- Docker
- Nginx
- Markdown
- Pandoc
- Paged.js
weeknotes:
  section: Stylo
  imap: [galae/détour.studio/stylo]
  mots: [Stylo]
---

Un logiciel pour toute la chaîne éditoriale scientifique, qui laisse voir ce qui se passe dans la machine. D'où des formats texte pour tout, comme en entrée de Pandoc : Markdown pour le texte, BibTeX pour la bibliographie, YAML pour les métadonnées.
