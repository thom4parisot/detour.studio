---
title: CartoBio
subtitle: Cartographier les parcelles cultivées en bio
description: |
  Réduire la charge de travail administratif pour les certifié·es, les auditeur·ices bio et les instructeur·ices PAC. En publier une cartographie d'intérêt environnemental.
categories:
- développement web
for: Agence Bio / <abbr title="Direction Interministérielle du Numérique">DINUM</abbr>
status: done
highlight-order: 1
date: 2020-02-03
date_until: 2024-06-30
keywords:
- CartoBio
stack:
- Docker
- Node.js
- Vue.js
- MaplibreGL
- PostgreSQL
- PostGIS
- GeoJSON
- OpenID Connect
with:
- Anne Faubry
- Aymeric Maillard
- Juliette Palumbo
- Mathilde Petit
- Maud Royer
- Roxann Khelif
keypoints:
  - "**Synchronisation**. L'organisme certificateur collecte et met à jour la même donnée qui lui sert à établir le certificat."
  - "**Historique de certification**. Vous gardez la main sur chaque donnée certifiée."
  - "**Import de données**. On ne recopie pas une donnée qui existe déjà ailleurs."
problem: |
  Les surfaces déclarées pour les aides PAC et les surfaces certifiées en bio ne concordaient pas, parfois à 0,1 hectare près. Les cas litigieux finissaient souvent au tribunal, avec le risque de rembourser les aides bio précédemment perçues.

  Beaucoup de fermes avaient déjà leur parcellaire sous forme numérique : logiciel d'assolement, déclaration viticole, déclaration à la MSA. Pendant les audits, les auditeur·ices recopiaient pourtant ces informations depuis des tableaux imprimés. C'était long, source d'erreurs, et l'information géographique se perdait.

  Il manquait des connecteurs pour faire circuler la donnée entre les acteurs de la certification bio, de l'installation de la ferme jusqu'à chaque audit et à l'instruction des aides.
contributions:
  - |
    **Développement web en mode lean**. Front et back, en prototypage rapide : pas d'architecture parfaite, mais un produit très évolutif, amélioré petit à petit et vérifié en entretiens.
  - |
    **Entretiens utilisateurs sur le terrain**. Auprès des fermes, des auditeur·ices et des organismes certificateurs, à chaque déplacement, pour tester le produit au plus près des usages.
  - |
    **Interconnexion avec les organismes certificateurs**. Interlocuteur technique de leurs directions informatiques. En deux ans de déploiement, 82 % du parcellaire bio cartographié, sans changer leur façon de travailler.
  - |
    **Connecteurs avec les sources de données**. Coordination avec les douanes, la MSA et les éditeurs de logiciels, pour ne plus recopier une donnée qui existe déjà ailleurs.
resources:
  - src: screenshot.webp
    title: Capture d'écran d'un parcellaire agricole bio
    type: cover
  - src: https://cartobio.agencebio.org
    title: Site web
    type: link
  - src: https://beta.gouv.fr/startups/cartobio.html
    title: Fiche projet
    type: link
  - src: https://github.com/agenceBio/cartobio-front
    title: Code source (front)
    type: link
  - src: https://github.com/agenceBio/cartobio-api
    title: Code source (API)
    type: link
  - src: https://www.data.gouv.fr/fr/datasets/616d6531c2951bbe8bd97771
    title: Jeu de données des parcelles cultivées en bio
    type: link
---

