# Mettre l'appli Blocs en ligne (gratuit, ~20 minutes)

Fichiers de l'appli : `index.html`, `config.js`, `manifest.json`, `sw.js`, dossier `icons/`.
Base de données : `supabase.sql`.

## 1. Supabase (la base partagée)
1. Créez un compte sur https://supabase.com (bouton « Start your project », connexion possible avec GitHub).
2. « New project » : nom `blocs`, un mot de passe de base (gardez-le), région « West EU (Paris) » ou proche. Plan Free.
3. Une fois le projet prêt : menu de gauche **SQL Editor** > **New query**.
4. Ouvrez `supabase.sql`, collez tout, cliquez **Run**. Le message « Success » doit apparaître.
5. Menu **Project Settings** > **API Keys** (ou **Data API**) : copiez
   - l'URL du projet (du type `https://abcd1234.supabase.co`)
   - la clé **publishable** (commence par `sb_publishable_`) ou, à défaut, la clé **anon**. Jamais la clé *secret* / *service_role*.
6. Collez-les dans `config.js` :
   ```js
   window.BLOCS_CONFIG = { supabaseUrl: "https://abcd1234.supabase.co", supabaseKey: "sb_publishable_..." };
   ```

## 2. GitHub Pages (l'hébergement de l'appli)
1. Sur GitHub : **+** > **New repository**, nom `blocs`, **Public** (GitHub Pages gratuit exige un dépôt public ; aucune donnée n'est dans le code, seulement la clé publique prévue pour ça).
2. Sur la page du dépôt vide : **uploading an existing file**, glissez `index.html`, `config.js`, `manifest.json`, `sw.js` et le dossier `icons`, puis **Commit changes**.
3. **Settings** > **Pages** > Source « Deploy from a branch », branche `main`, dossier `/ (root)`, **Save**.
4. Après 1 à 2 minutes l'adresse s'affiche : `https://VOTRE-NOM.github.io/blocs/`.

## 3. Sur les téléphones
- iPhone (Safari) : ouvrir l'adresse > bouton Partager > « Sur l'écran d'accueil ».
- Android (Chrome) : menu ⋮ > « Installer l'application » / « Ajouter à l'écran d'accueil ».
- Chacun entre sa bucque une fois, elle est mémorisée sur le téléphone.
- Les 5 murs (Mur 1, 2, 3, 5, 6) sont déjà créés par le script SQL.

## Bon à savoir
- Pas de mot de passe : quiconque a l'adresse de l'appli et connaît une bucque peut l'utiliser. Ne partagez l'adresse qu'avec le groupe.
- Renommer ou supprimer un mur : voir les commandes en bas de `supabase.sql`.
- Capacité : les photos sont réduites (~200 à 300 Ko). L'offre gratuite (500 Mo) tient environ 1 500 blocs.
- Un projet Supabase gratuit sans aucune activité pendant 7 jours est mis en pause ; il se relance en un clic depuis le tableau de bord.
