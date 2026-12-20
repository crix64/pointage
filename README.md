# Pointage

App iPhone (SwiftUI, iOS 17+) qui relève ta position GPS **toutes les 15 minutes pile** pendant tes heures de travail. Chaque journée donne un **journal PDF** infalsifiable, envoyé automatiquement par mail le soir. C'est une preuve de présence quand il n'y a pas de pointeuse.

## Fonctionnement

| Fonction | Détail |
|---|---|
| Démarrage | Bouton **Démarrer la journée**, ou automatique quand tu quittes ton **domicile** ou ton **dépôt** (dans les 2 h avant ton heure de début) |
| Rappel | Notification si la journée n'a pas démarré X min après l'heure prévue, avec un bouton « Démarrer » |
| Relevés | Un point à xx:00, xx:15, xx:30 et xx:45 (GPS précis pendant 25 s autour de chaque quart d'heure), plus un au début et à la fin |
| Pause | Bouton **Pause** / **Reprendre**, aucun point pendant la pause |
| Fin | Bouton **Fin**, ou automatique à l'heure de fin prévue. Une journée oubliée est clôturée automatiquement le lendemain |
| Planning | Semaine type, 14 prochains jours modifiables, congés, jours fériés français calculés automatiquement, rappel le dimanche à 19 h |
| Journal | PDF (résumé, carte, tableau heure / adresse / coordonnées / précision, empreintes) + fichier de preuve JSON |
| Envoi | Mail automatique via Brevo à la clôture, avec nouvelle tentative si pas de réseau |
| Écrans | Aujourd'hui (carte + points), Historique (calendrier), Planning, Réglages |
| Widget | Écran d'accueil (petit / moyen) et écran verrouillé : statut, nombre de points, dernier relevé |

Les fichiers sont aussi dans **Fichiers › Sur mon iPhone › Pointage › Journaux**.

## Valeur de preuve

- Chaque point contient l'empreinte SHA-256 du point précédent (chaîne de hachage). Si on modifie, supprime ou insère un point, la chaîne devient invalide.
- À la clôture, le journal est **figé** : l'app refuse de le réécrire.
- Le mail contient les empreintes SHA-256 du PDF et du fichier JSON. Le mail est horodaté par un serveur tiers (Brevo et ta boîte mail), ce qui prouve la date : un fichier modifié plus tard n'aurait plus la même empreinte.
- Pour vérifier un journal sur PC :

```powershell
python outils\verifier_journal.py Pointage_2026-12-21_preuve.json.txt --pdf Pointage_2026-12-21.pdf
```

> Brevo refuse les pièces jointes `.json` : le fichier de preuve est donc joint en `.json.txt`. Le contenu est identique.

## Mise en place (une seule fois)

Même circuit que tes autres apps (Filtre Appels, Programme TV, Passerelle). Le dépôt est **public**, donc les minutes GitHub Actions sont illimitées.

### 1. Identifiants et app (comme pour Filtre Appels)

1. Sur developer.apple.com, dans **Identifiers** :
   - crée l'App Group `group.com.crix.pointage` ;
   - crée les App IDs `com.crix.pointage` et `com.crix.pointage.widget` ;
   - sur les deux App IDs, coche **App Groups** et associe-y le groupe.
2. Sur App Store Connect, **Apps › +** › Nouvelle app iOS, avec l'identifiant de lot `com.crix.pointage`. Le nom doit être unique sur l'App Store : mets par exemple « Pointage Crix ». Sur l'iPhone, l'app s'affichera « Pointage ».

### 2. Secrets GitHub

Dans **Settings › Secrets and variables › Actions** du dépôt `pointage`, crée les 3 mêmes secrets que dans tes autres dépôts :

| Secret | Valeur |
|---|---|
| `ASC_KEY_ID` | ID de ta clé API App Store Connect |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8_BASE64` | le `.p8` en base64 |

GitHub ne permet pas de relire un secret. Si tu n'as plus la valeur base64, recalcule-la dans PowerShell :

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXX.p8"))
```

### 3. Lancer l'envoi

Onglet **Actions › Envoi sur TestFlight › Run workflow**. Il se relance aussi tout seul le 1er de chaque mois, pour éviter l'expiration des 90 jours.

Étapes du workflow :
1. génération du projet (XcodeGen) ;
2. tests unitaires sur simulateur ;
3. archive sans certificat (signature ad hoc) ;
4. vérification que l'App Group est bien présent ;
5. envoi : Apple signe à l'envoi.

La version apparaît dans TestFlight environ 15 minutes après.

### 4. Codemagic (facultatif)

`codemagic.yaml` fait exactement la même chose. Dans codemagic.io, ajoute l'app `crix64/pointage`, puis crée le groupe de variables **`app_store`** avec les 3 mêmes valeurs, cochées Secret. Lance ensuite **Start new build › Pointage vers TestFlight**. Le numéro de build (minutes depuis 1970) est calculé de la même façon des deux côtés, donc pas de conflit.

### 5. Brevo (envoi des mails)

1. Crée un compte gratuit sur brevo.com (300 mails par jour).
2. **Expéditeurs & IP › Expéditeurs** : ajoute et valide l'adresse qui enverra les journaux.
3. **SMTP & API › Clés API** : génère une clé (elle commence par `xkeysib-`).
4. Dans l'app, onglet **Réglages** : colle la clé, puis **Enregistrer la clé dans le trousseau**. Renseigne l'adresse d'envoi validée et le destinataire, puis **Envoyer un mail de test**.

### 6. Premier lancement sur l'iPhone

1. Autorise les notifications.
2. Touche **Autoriser la localisation**, puis **Passer en « Toujours »**. Si iOS ne propose pas « Toujours » : Réglages iOS › Pointage › Position › **Toujours** + **Position exacte**.
3. **Réglages** : ton nom, puis **Enregistrer ici** sur place, une fois au domicile et une fois au dépôt.
4. **Planning** : règle ta semaine type.
5. Ajoute le widget : appui long sur l'écran d'accueil › + › Pointage.

## Bon à savoir

- **Ne ferme pas l'app** en la balayant vers le haut dans le sélecteur pendant la journée : iOS arrêterait l'enregistrement. Verrouiller l'écran ou changer d'app ne pose pas de problème.
- Le GPS actif en arrière-plan consomme de la batterie pendant les heures de travail. C'est le prix des 15 minutes pile. La flèche bleue de localisation reste affichée pendant l'enregistrement.
- Si le téléphone est éteint ou n'a aucun signal GPS, le point manque dans le journal : le trou est visible sur le PDF.
- Le **mode Économie d'énergie** peut retarder un relevé de quelques secondes.

## Structure

```
project.yml                     Projet Xcode (XcodeGen)
codemagic.yaml                  Même envoi TestFlight depuis Codemagic (facultatif)
.github/workflows/testflight.yml Envoi TestFlight (à la demande + le 1er du mois)
ci/                             Scripts communs : XcodeGen, tests, archive + envoi
ExportOptions.plist             Options d'envoi App Store Connect
Shared/SharedState.swift        Données partagées app ↔ widget
Pointage/App/                   Point d'entrée, AppDelegate, tâche de fond
Pointage/Model/                 Journal (chaîne SHA-256), planning, jours fériés
Pointage/Services/              GPS, PDF, mail Brevo, notifications, stockage, trousseau
Pointage/Views/                 Écrans SwiftUI
PointageWidget/                 Widget
PointageTests/                  Tests unitaires (lancés avant chaque envoi)
outils/verifier_journal.py      Vérification d'un journal sur PC
```

## Dépannage

| Problème | Solution |
|---|---|
| Workflow : « Secrets … manquants » | Crée les 3 secrets du dépôt (étape 2) |
| Envoi refusé : app introuvable | Crée l'app dans App Store Connect avec le lot `com.crix.pointage` (étape 1), puis relance |
| Erreur « pas d'App Group » | Coche App Groups et associe `group.com.crix.pointage` sur les **deux** App IDs (étape 1), puis relance |
| Pas de points écran verrouillé | Localisation sur « Toujours » + « Position exacte », et l'app ne doit pas avoir été fermée de force |
| Le démarrage auto ne se déclenche pas | Démarrage auto activé, lieu enregistré, autorisation « Toujours », et départ dans la plage (2 h avant le début → heure de fin) |
| Mail non reçu | Réglages › Envoyer un mail de test. Vérifie que l'expéditeur est **validé** dans Brevo et regarde dans les spams |
| Envoi « en attente » | Pas de réseau à la clôture : l'app réessaie à l'ouverture et en tâche de fond. Bouton **Réessayer** dans Réglages |
