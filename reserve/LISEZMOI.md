# Réserve

Images, polices et essais que l'add-on ne charge plus, gardés pour s'en resservir.

Ce dossier n'entre jamais dans une version publiée : `tools/package_addon.py` ne prend que le
dossier `GrudgeLedger/`. Il reste dans le dépôt pour garder la trace de ce qu'on avait.

- `Media/` reprend la place d'origine de chaque fichier sous `GrudgeLedger/Media/`.
  Pour réutiliser un fichier, le remettre à la même place dans `GrudgeLedger/Media/`
  (`git mv reserve/Media/X GrudgeLedger/Media/X`) : les tests le vérifient de nouveau.
- `retires-0.63.1.txt` : les 62 fichiers retirés de la 0.63.1 (audit du 01/12), avec leur
  chemin d'origine. Aucun code ne les chargeait.
- Quatre papiers tribaux d'essai (`AfficheNainForge`, `AfficheNainMontagne`,
  `AfficheOrcTempetes`, `AfficheTrollCite`, 28/11) : écartés de la page Horde parce que leur
  partie unie laissait trop peu de place pour un texte lisible.
- Polices Germania One et New Rocker (licence SIL OFL 1.1, fichiers `OFL-*.txt` à côté) :
  remplacées par Skranji Bold pour la Horde le 28/11. Si l'une revient dans l'add-on, remettre
  sa ligne dans `GrudgeLedger/CREDITS.txt`.
- `tests/` : deux fichiers d'essai vidés (25/11), restés hors du dépôt dans `tests/` ; rangés ici le 01/12.
- `cles-retirees-2026-12-13.txt` : les 29 clés de traduction qu'aucun code ne lisait plus (audit du 13/12),
  avec leurs quatre traductions (esES, enUS, deDE, ptBR) pour pouvoir les remettre.
