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

### 1. Apple Developer (developer.apple.com › Certificates, IDs & Profiles)

1. **Identifiers › App Groups** : crée `group.com.crix64.pointage`.
2. **Identifiers › App IDs** : crée `com.crix64.pointage` (nom « Pointage ») et `com.crix64.pointage.widget` (nom « Pointage Widget »). Sur **les deux**, coche **App Groups** et associe-y `group.com.crix64.pointage`.

> Fais cette étape **avant** le premier build. Sinon les profils créés par Codemagic n'incluent pas l'App Group et la signature échoue.

### 2. App Store Connect

1. **Apps › +** › Nouvelle app : plateforme iOS, identifiant de lot `com.crix64.pointage`. Le nom doit être unique sur l'App Store : mets par exemple « Pointage Crix ». Sur l'iPhone, l'app s'affichera quand même « Pointage ».
2. Dans **Informations sur l'app**, note l'**identifiant Apple**, un nombre à 10 chiffres. Ce sera `APP_STORE_APPLE_ID`.
3. **Utilisateurs et accès › Intégrations › Clés API App Store Connect** : génère une clé avec le rôle **App Manager**. Note l'**Issuer ID** et le **Key ID**, puis télécharge le fichier `.p8` (téléchargeable une seule fois).
4. **TestFlight › Testeurs internes** : ajoute-toi.

### 3. Clé du certificat de distribution

Dans PowerShell :

```powershell
ssh-keygen -t rsa -b 2048 -m PEM -f cert_key -q -N '""'
```

Le contenu du fichier `cert_key` (avec `-----BEGIN RSA PRIVATE KEY-----`) va dans `CERTIFICATE_PRIVATE_KEY`. Codemagic crée le certificat avec cette clé s'il n'en existe pas déjà. Ne mets jamais ce fichier dans le dépôt.

> Tu as déjà un certificat de distribution (.p12) pour tes autres apps ? Tu peux réutiliser sa clé privée : `openssl pkcs12 -in certificat.p12 -nocerts -nodes -out cert_key` (avec `-legacy` si OpenSSL 3 râle). Apple limite le nombre de certificats de distribution, donc mieux vaut réutiliser.

### 4. Codemagic

1. **Add application** › GitHub › `crix64/pointage` › type **Other**, configuration par `codemagic.yaml`.
2. **Environment variables** › crée le groupe **`pointage`** avec ces variables, toutes cochées **Secret** :

| Variable | Valeur |
|---|---|
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID |
| `APP_STORE_CONNECT_KEY_IDENTIFIER` | Key ID |
| `APP_STORE_CONNECT_PRIVATE_KEY` | contenu complet du `.p8` |
| `CERTIFICATE_PRIVATE_KEY` | contenu complet de `cert_key` |
| `APP_STORE_APPLE_ID` | identifiant numérique de l'app |

3. Lance le workflow **Pointage → TestFlight**. Ensuite, chaque push sur `main` relance un build.

Le workflow génère le projet (XcodeGen), lance les tests unitaires sur simulateur, signe, numérote le build et envoie l'IPA sur **TestFlight**. Compte 10 à 20 min de traitement chez Apple avant de pouvoir l'installer depuis l'app TestFlight.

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
codemagic.yaml                  Build + tests + TestFlight
Shared/SharedState.swift        Données partagées app ↔ widget
Pointage/App/                   Point d'entrée, AppDelegate, tâche de fond
Pointage/Model/                 Journal (chaîne SHA-256), planning, jours fériés
Pointage/Services/              GPS, PDF, mail Brevo, notifications, stockage, trousseau
Pointage/Views/                 Écrans SwiftUI
PointageWidget/                 Widget
PointageTests/                  Tests unitaires (lancés par Codemagic)
outils/verifier_journal.py      Vérification d'un journal sur PC
```

## Dépannage

| Problème | Solution |
|---|---|
| Build : « Provisioning profile doesn't include the com.apple.security.application-groups entitlement » | Étape 1 non faite : active App Groups sur les deux App IDs, puis relance le build (de nouveaux profils seront créés) |
| Build : « There are no certificates » ou trop de certificats | Vérifie `CERTIFICATE_PRIVATE_KEY`, ou réutilise la clé de ton .p12 existant (étape 3) |
| Build : erreur sur le numéro de build | Vérifie `APP_STORE_APPLE_ID` (le nombre, pas le bundle ID) |
| Pas de points écran verrouillé | Localisation sur « Toujours » + « Position exacte », et l'app ne doit pas avoir été fermée de force |
| Le démarrage auto ne se déclenche pas | Démarrage auto activé, lieu enregistré, autorisation « Toujours », et départ dans la plage (2 h avant le début → heure de fin) |
| Mail non reçu | Réglages › Envoyer un mail de test. Vérifie que l'expéditeur est **validé** dans Brevo et regarde dans les spams |
| Envoi « en attente » | Pas de réseau à la clôture : l'app réessaie à l'ouverture et en tâche de fond. Bouton **Réessayer** dans Réglages |
