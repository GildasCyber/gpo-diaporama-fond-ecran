# Variante sans script : diaporama par préférences GPO uniquement

Ce mode opératoire obtient le même résultat que le [guide principal](README.md) (fond d'écran et écran de veille qui défilent), **sans exécuter aucun script sur les postes**. Il est destiné aux environnements où PowerShell est restreint ou bloqué (stratégie d'exécution imposée, AppLocker, WDAC, mode de langage restreint).

Il n'utilise que des fonctions standard des GPO : modèles d'administration, préférences « Registre », « Fichiers » et « Fichiers .ini ».

> **Droits requis :** administrateur du domaine (ou droits délégués) pour écrire dans NETLOGON et modifier des GPO.
> **Testé sur :** Windows 11 24H2/25H2, domaine Windows Server 2025, avec des valeurs relevées sur un poste et appliquées sur un autre poste, pour un utilisateur qui n'avait jamais eu de diaporama.

## Sommaire

1. [Comprendre le principe](#1-comprendre-le-principe)
2. [Les valeurs codées : ce qu'elles sont et pourquoi on peut les réutiliser](#2-les-valeurs-codées--ce-quelles-sont-et-pourquoi-on-peut-les-réutiliser)
3. [Prérequis et valeurs de référence](#3-prérequis-et-valeurs-de-référence)
4. [Étape 1 : déposer les images](#4-étape-1--déposer-les-images)
5. [Étape 2 : GPO ordinateur, copie locale des images](#5-étape-2--gpo-ordinateur-copie-locale-des-images)
6. [Étape 3 : GPO utilisateur](#6-étape-3--gpo-utilisateur)
7. [Application et validation](#7-application-et-validation)
8. [Régénérer les valeurs codées (autre chemin, autre version de Windows)](#8-régénérer-les-valeurs-codées-autre-chemin-autre-version-de-windows)
9. [Dépannage](#9-dépannage)
10. [Comparaison avec la méthode par scripts](#10-comparaison-avec-la-méthode-par-scripts)

---

## 1. Comprendre le principe

### Ce que Windows enregistre quand un utilisateur active un diaporama

Quand un utilisateur choisit lui-même un diaporama (Paramètres > Personnalisation > Arrière-plan > Diaporama, ou l'écran de veille « Photos »), Windows **n'utilise aucun programme particulier** : il note simplement le choix de l'utilisateur dans son profil, à trois endroits.

| Fonction | Où Windows l'enregistre | Ce qui est enregistré |
|---|---|---|
| Fond d'écran : **dossier** du diaporama | Fichier `%APPDATA%\Microsoft\Windows\Themes\slideshow.ini`, section `[Slideshow]`, ligne `ImagesRootPIDL` | Le dossier d'images, sous forme codée |
| Fond d'écran : **rythme** du diaporama | Registre `HKCU\Control Panel\Personalization\Desktop Slideshow`, valeurs `Interval` et `Shuffle` | L'intervalle entre deux images (en millisecondes) et l'ordre aléatoire |
| Écran de veille Photos : **dossier** et rythme | Registre `HKCU\Software\Microsoft\Windows Photo Viewer\Slideshow\Screensaver`, valeurs `EncryptedPIDL`, `Speed`, `Shuffle` | Le dossier d'images (codé), la vitesse et l'ordre aléatoire |

À chaque ouverture de session, l'Explorateur Windows relit ces informations et lance le diaporama en conséquence.

### L'idée de la méthode

Puisque le diaporama n'est « que » ces quelques valeurs dans le profil de l'utilisateur, il suffit de **les écrire nous-mêmes dans chaque profil**. C'est exactement ce que savent faire les **préférences de stratégie de groupe** (GPP) :

- la préférence **Registre** écrit des valeurs dans `HKEY_CURRENT_USER` de chaque utilisateur ;
- la préférence **Fichiers .ini** écrit une ligne dans un fichier `.ini` du profil de chaque utilisateur.

Les préférences sont réappliquées à chaque actualisation des GPO : si un réglage est modifié ou supprimé, il est rétabli automatiquement. Les **modèles d'administration** complètent le dispositif : ils imposent l'écran de veille et empêchent l'utilisateur de modifier l'arrière-plan.

En résumé, on ne « programme » rien : on **reproduit, par GPO, l'état dans lequel Windows se trouve quand un utilisateur a configuré le diaporama lui-même**.

---

## 2. Les valeurs codées : ce qu'elles sont et pourquoi on peut les réutiliser

### Qu'est-ce qu'un PIDL ?

Windows ne mémorise pas le dossier du diaporama sous forme de texte (`C:\...`), mais sous la forme d'un **PIDL** (*pointer to an item identifier list*) : c'est la façon dont l'Explorateur désigne en interne un élément (lecteur, dossier, fichier). Un PIDL est une suite d'octets ; Windows l'encode en texte pour pouvoir le ranger dans le registre ou dans un fichier `.ini`.

- `EncryptedPIDL` (écran de veille) : PIDL encodé en Base64. Malgré son nom, **il n'est pas chiffré**.
- `ImagesRootPIDL` (fond d'écran) : même principe, avec un encodage propre à ce fichier.

Ces valeurs **ne peuvent pas être écrites à la main** : on les obtient en configurant une fois le diaporama sur un poste modèle, puis en les relevant (voir [section 8](#8-régénérer-les-valeurs-codées-autre-chemin-autre-version-de-windows)).

### Pourquoi la même valeur fonctionne sur tous les postes

Le PIDL décrit un **chemin local** (`C:\ProgramData\Diaporama\FondsEcran`), dossier par dossier. Il ne contient ni nom de poste, ni domaine, ni compte utilisateur. Il contient aussi quelques informations sur les dossiers du poste d'origine (dates), mais Windows retrouve le dossier par son **nom** : les tests ont montré que des valeurs relevées sur un poste fonctionnent sur un autre poste, où le dossier a été créé à un autre moment.

### Les limites à connaître

- **Le chemin doit être strictement identique** sur tous les postes (même lecteur, mêmes noms de dossiers). C'est pourquoi la GPO ordinateur copie toujours les images au même endroit (étape 2).
- **Version de Windows** : la méthode a été validée sur Windows 11 24H2/25H2. Sur une autre version (Windows 10 notamment), le format interne peut différer : valider d'abord sur un poste pilote, et régénérer les valeurs si besoin ([section 8](#8-régénérer-les-valeurs-codées-autre-chemin-autre-version-de-windows)).

---

## 3. Prérequis et valeurs de référence

- **Images** : les images fournies, au format JPG ou PNG.
- **Deux GPO** : une GPO liée à l'OU des **postes** (configuration ordinateur) et la GPO **utilisateur** qui gère le fond d'écran / l'écran de veille, ou une nouvelle GPO liée à l'OU des **utilisateurs**.
- **Valeurs à décider** : intervalle de changement du fond d'écran, délai avant l'écran de veille, mot de passe à la sortie de la veille.

Valeurs codées de référence, **valables pour le dossier `C:\ProgramData\Diaporama\FondsEcran`** sur Windows 11 24H2/25H2 :

**`ImagesRootPIDL`** (fond d'écran) :

```
JFAFA8BUg/E0gouOpBhoYjAArADMdmBAvMkOcBAAAAAAAAAAAAAAAAAAAAAAAAAYAEDAAAAAAkYXjjnEgAlUPdkUB53MAAASAkAAEAw7+GIWEtTidNOeuAAAAQUDAAAAAEAAAAAAAAAAAAAAAAAAAAQ+i/RAQBgcA8GAnBgcAEGAtBARAEGA0BQYAAAAYAAXAEDAAAAAAkYXjjHEgQUSBB1TS5XMAAARAkAAEAw7+mYXjjXidNOeuAAAAon0BAAAAcBAAAAAAAAAAAAAAAAAAAQ+i/RAEBQaAEGAwBwbAIHAhBQbAEGAAAAGA4FAxAAAAAAAJ2144BBIG9kTENVR+FDAAYEAJAABA8uvJ2144lYXjjnLAAAAl8dAAAAAUAAAAAAAAAAAAAAAAAAAAobhZEgRA8GAuBAZAMHAFBwYAIHAhBgbAAAAYAAAAA
```

**`EncryptedPIDL`** (écran de veille) :

```
FAAfUOBP0CDqOmkQotgIACswMJ0ZAC9DOlwAAAAAAAAAAAAAAAAAAAAAAAAAYAAxAAAAAACJXcd7EiBQUk9HUkF+MwAASAAJAAQA776BWEQ7iV3Hey4AAABEDQAAAAABAAAAAAAAAAAAAAAAAAAAXvBtAFAAcgBvAGcAcgBhAG0ARABhAHQAYQAAABgAXAAxAAAAAACJXeN4ECBESUFQT1J+MQAARAAJAAQA776JXeN4iV0CeS4AAAB60gEAAAAXAAAAAAAAAAAAAAAAAAAAqJ0XAUQAaQBhAHAAbwByAGEAbQBhAAAAGABeADEAAAAAAIld43gQIEZPTkRTRX4xAABGAAkABADvvold43iJXeN4LgAAACXfAQAAABQAAAAAAAAAAAAAAAAAAAC6hRkBRgBvAG4AZABzAEUAYwByAGEAbgAAABgAAAA=
```

Toujours **copier-coller** ces valeurs, ne jamais les retaper : un seul caractère faux suffit à les rendre inutilisables.

---

## 4. Étape 1 : déposer les images

Les images sont placées sur NETLOGON, partage présent sur chaque contrôleur de domaine, répliqué automatiquement et lisible par tous les ordinateurs du domaine. Dans un **PowerShell exécuté en tant qu'administrateur** sur un poste d'administration (PowerShell n'est utilisé ici que par l'administrateur, jamais sur les postes des utilisateurs) :

```powershell
New-Item -ItemType Directory \\<domaine>\NETLOGON\FondsEcran
Copy-Item C:\Temp\Images\* \\<domaine>\NETLOGON\FondsEcran\
Get-ChildItem \\<domaine>\NETLOGON\FondsEcran
```

Remplacer `<domaine>` par le nom DNS du domaine (ex. `contoso.local`) et adapter le chemin source. La copie peut aussi se faire avec l'Explorateur lancé en administrateur, ou en local sur un DC dans `C:\Windows\SYSVOL\domain\scripts\FondsEcran`.

---

## 5. Étape 2 : GPO ordinateur, copie locale des images

**Pourquoi :** les diaporamas lisent un dossier **local**. Copier les images sur chaque poste garantit qu'elles sont disponibles même si le réseau est lent ou coupé, et surtout que le dossier se trouve **toujours au même chemin**, condition pour que les valeurs codées fonctionnent (section 2). La copie est faite côté ordinateur, avec le compte SYSTEM, seul à pouvoir écrire dans `C:\ProgramData` ; les utilisateurs peuvent lire les images, mais pas les modifier ni les supprimer.

Dans la GPO liée à l'OU des postes : **Configuration ordinateur > Préférences > Paramètres Windows > Fichiers > Nouveau > Fichier**

| Champ | Valeur |
|---|---|
| Action | **Remplacer** |
| Fichier(s) source | `\\<domaine>\NETLOGON\FondsEcran\*` |
| Fichier de destination | `C:\ProgramData\Diaporama\FondsEcran` |

**Pourquoi « Remplacer » :** l'action « Mettre à jour » crée les fichiers absents mais ne réécrit pas un fichier déjà présent ; une image modifiée sous le même nom ne serait jamais redistribuée. « Remplacer » recopie les fichiers à chaque actualisation.

Contrairement à la méthode par scripts, aucun réglage du délai des scripts d'ouverture de session n'est nécessaire.

---

## 6. Étape 3 : GPO utilisateur

Tous les réglages suivants sont dans **Configuration utilisateur**, car le fond d'écran et l'écran de veille appartiennent au profil de chaque utilisateur.

### 6.1 Modèles d'administration : imposer et verrouiller

Chemin : **Configuration utilisateur > Stratégies > Modèles d'administration > Panneau de configuration > Personnalisation**, sauf mention contraire.

| Paramètre | Valeur | Ce que ça fait et pourquoi |
|---|---|---|
| Bureau > Bureau > **Papier peint du Bureau** | **Non configuré** | Ce paramètre impose une image fixe ; s'il est activé, il écrase le diaporama. |
| Empêcher la modification de l'arrière-plan du Bureau | Activé | Grise le choix de l'arrière-plan dans Paramètres : l'utilisateur ne peut pas désactiver le diaporama. |
| Activer l'écran de veille | Activé | Rend l'écran de veille obligatoire. |
| Forcer un écran de veille spécifique | Activé : `PhotoScreensaver.scr` | Impose l'écran de veille « Photos », livré avec Windows, qui fait défiler les images d'un dossier. |
| Dépassement du délai d'expiration de l'écran de veille | Activé : délai choisi, **en secondes** (ex. 600 = 10 min) | Temps d'inactivité avant le démarrage de l'écran de veille. |
| Protéger l'écran de veille par mot de passe | Selon le besoin | Verrouille la session à la sortie de l'écran de veille (recommandé). |

Ces paramètres imposent **quel** écran de veille utiliser, mais pas **quel dossier** il doit afficher : c'est le rôle de la préférence Registre ci-dessous.

### 6.2 Préférence Registre : le rythme du fond d'écran et le dossier de l'écran de veille

Chemin : **Configuration utilisateur > Préférences > Paramètres Windows > Registre > Nouveau > Élément Registre**. Créer les 5 éléments ci-dessous, tous avec **Action = Remplacer** et **Ruche = HKEY_CURRENT_USER**. Un élément correspond à **une** valeur : la clé est le dossier du registre, le nom de valeur est l'entrée, les données sont son contenu.

**Écran de veille**, clé `Software\Microsoft\Windows Photo Viewer\Slideshow\Screensaver` :

| Nom de valeur | Type | Données | Rôle |
|---|---|---|---|
| `EncryptedPIDL` | REG_SZ | valeur `EncryptedPIDL` de la [section 3](#3-prérequis-et-valeurs-de-référence) | Dossier d'images de l'écran de veille |
| `Speed` | REG_DWORD | `1` | Vitesse de défilement : 0 lent, 1 moyen, 2 rapide |
| `Shuffle` | REG_DWORD | `1` | 1 = ordre aléatoire, 0 = ordre alphabétique |

**Fond d'écran**, clé `Control Panel\Personalization\Desktop Slideshow` :

| Nom de valeur | Type | Données | Rôle |
|---|---|---|---|
| `Interval` | REG_DWORD | intervalle **en millisecondes**, saisi en **Décimal** | Temps entre deux images |
| `Shuffle` | REG_DWORD | `1` | 1 = ordre aléatoire, 0 = ordre alphabétique |

Correspondances pour `Interval` : 1 min = `60000`, 5 min = `300000`, 10 min = `600000`, 30 min = `1800000`.

> **Attention à la base :** pour une valeur REG_DWORD, la fenêtre propose par défaut l'**hexadécimal**. Saisir `60000` en hexadécimal donne 393 216 ms (environ 6,5 min). Cocher **Décimal** avant de saisir.

### 6.3 Préférence Fichiers .ini : le dossier du fond d'écran

Le dossier du diaporama du Bureau n'est pas dans le registre, mais dans le fichier `slideshow.ini` du profil de l'utilisateur. La préférence **Fichiers .ini** permet d'y écrire une ligne ; elle crée le fichier s'il n'existe pas.

Chemin : **Configuration utilisateur > Préférences > Paramètres Windows > Fichiers .ini > Nouveau > Fichier .ini**

| Champ | Valeur |
|---|---|
| Action | **Remplacer** |
| Chemin d'accès du fichier | `%AppDataDir%\Microsoft\Windows\Themes\slideshow.ini` |
| Nom de la section | `Slideshow` |
| Nom de la propriété | `ImagesRootPIDL` |
| Valeur de la propriété | valeur `ImagesRootPIDL` de la [section 3](#3-prérequis-et-valeurs-de-référence) |

`%AppDataDir%` est une variable des préférences GPO : elle désigne le dossier `AppData\Roaming` de l'utilisateur concerné. Le fichier obtenu sur chaque poste est :

```ini
[Slideshow]
ImagesRootPIDL=JFAFA8BUg/E0gouOpBhoYj...
```

C'est la présence de ce fichier, avec les valeurs `Interval` et `Shuffle` du registre, qui indique à l'Explorateur qu'un diaporama est actif et quel dossier lire.

---

## 7. Application et validation

Rien n'est à faire sur les postes :

1. **Images** : copiées à la prochaine actualisation des GPO ordinateur (au démarrage, ou en arrière-plan sous 90 à 120 minutes).
2. **Réglages utilisateur** : écrits à l'ouverture de session et à chaque actualisation des GPO utilisateur.
3. **Diaporamas** : l'Explorateur les lance à l'ouverture de session.

**Cas d'un nouveau profil** (première connexion d'un utilisateur sur un poste) : lors de cette toute première session, **ni le fond d'écran ni l'écran de veille ne défilent**. L'Explorateur lit les réglages du diaporama au tout début de la session, avant que les préférences GPO ne les aient écrits dans ce profil neuf. Tout est en place dès la **connexion suivante**. Les utilisateurs qui ont déjà un profil sur le poste ne sont pas concernés : les valeurs sont déjà écrites quand ils ouvrent leur session.

Points à faire constater sur un poste pilote (retour dans le ticket) :

1. Le fond d'écran change après l'intervalle choisi.
2. Après le délai d'inactivité, l'écran de veille fait défiler les images.
3. Dans Paramètres > Personnalisation > Arrière-plan, le choix est grisé.

---

## 8. Régénérer les valeurs codées (autre chemin, autre version de Windows)

### À quoi sert cette section

Les deux valeurs codées sont fabriquées par Windows lui-même : personne ne sait les écrire à la main. Windows ne les crée qu'au moment où quelqu'un règle un diaporama sur un poste. Pour les obtenir, on fait donc ce réglage **une fois, à la main**, sur un poste, puis on va lire ce que Windows a écrit et on le recopie dans la GPO, qui le distribue ensuite à tous les postes.

**Quand le faire :** normalement jamais, puisque les valeurs pour `C:\ProgramData\Diaporama\FondsEcran` sont fournies en [section 3](#3-prérequis-et-valeurs-de-référence). Ce relevé n'est nécessaire que si le dossier des images est différent, ou si le parc utilise une autre version de Windows (Windows 10 par exemple).

### Avant de commencer

- **Compte à utiliser** : ouvrir la session avec un compte qui ne reçoit **pas** la GPO utilisateur du diaporama (par exemple le compte administrateur local du poste). Sinon, les réglages d'arrière-plan et d'écran de veille sont grisés et rien ne peut être choisi.
- **Images présentes** : vérifier que le dossier local des images (ex. `C:\ProgramData\Diaporama\FondsEcran`) existe et contient les images ; c'est la GPO ordinateur (étape 2) qui les copie.
- **Afficher les dossiers cachés** : `ProgramData` est un dossier caché. Ouvrir l'Explorateur de fichiers, puis **Affichage > Afficher > Éléments masqués**.

### Partie A : valeur du fond d'écran (`ImagesRootPIDL`)

1. Clic droit sur le Bureau > **Personnaliser** > **Arrière-plan**.
2. Dans « Personnaliser votre arrière-plan », choisir **Diaporama**.
3. Cliquer sur **Parcourir**. Dans la fenêtre qui s'ouvre, taper `C:\ProgramData\Diaporama` dans la barre d'adresse puis Entrée ; cliquer une fois sur **FondsEcran**, puis sur **Choisir ce dossier**.
4. **Windows + R**, taper `notepad %APPDATA%\Microsoft\Windows\Themes\slideshow.ini`, Entrée.
5. Le Bloc-notes affiche une ligne `ImagesRootPIDL=...` : copier **tout ce qui suit le signe `=`**. C'est la valeur du fond d'écran.

### Partie B : valeur de l'écran de veille (`EncryptedPIDL`)

1. **Windows + R**, taper `control desk.cpl,,@screensaver`, Entrée : la fenêtre « Paramètres de l'écran de veille » s'ouvre.
2. Dans la liste, choisir **Photos**, puis cliquer sur **Paramètres…**.
3. Cliquer sur **Parcourir**, déplier **Ce PC > Disque local (C:) > ProgramData > Diaporama**, sélectionner **FondsEcran**, puis **OK**.
4. Cliquer sur **Enregistrer**, puis sur **OK**.
5. **Windows + R**, taper `regedit`, Entrée (accepter la demande d'autorisation).
6. Coller ce chemin dans la barre d'adresse en haut de l'Éditeur du Registre, puis Entrée :
   `HKEY_CURRENT_USER\Software\Microsoft\Windows Photo Viewer\Slideshow\Screensaver`
7. Double-cliquer sur **EncryptedPIDL** ; dans « Données de la valeur », faire **Ctrl + A** puis **Ctrl + C**. C'est la valeur de l'écran de veille.

### Ensuite

- Coller la valeur de la partie A dans l'élément **Fichiers .ini** de la GPO utilisateur (champ « Valeur de la propriété », [section 6.3](#63-préférence-fichiers-ini--le-dossier-du-fond-décran)).
- Coller la valeur de la partie B dans l'élément **Registre** `EncryptedPIDL` ([section 6.2](#62-préférence-registre--le-rythme-du-fond-décran-et-le-dossier-de-lécran-de-veille)).

Si PowerShell est disponible sur ce poste modèle, les scripts du dossier [`scripts/`](scripts/) font le réglage automatiquement ; il ne reste alors qu'à relever les valeurs (étapes A4-A5 et B5-B7).

---

## 9. Dépannage

| Symptôme | Cause probable | Vérification / correction |
|---|---|---|
| Image fixe qui revient | Une GPO impose « Papier peint du Bureau » | `gpresult /h rapport.html` : repérer la GPO gagnante et passer ce paramètre à Non configuré. |
| Le fond ne défile pas | `slideshow.ini` absent ou valeur incorrecte | Vérifier le fichier `%APPDATA%\Microsoft\Windows\Themes\slideshow.ini` et sa ligne `ImagesRootPIDL` ; vérifier que la valeur a été collée sans modification. Fermer et rouvrir la session. |
| Le fond défile trop vite ou trop lentement | `Interval` saisi en hexadécimal | Rouvrir l'élément Registre, cocher Décimal, ressaisir la valeur en millisecondes. |
| Rien ne défile à la première connexion d'un utilisateur | Comportement normal pour un nouveau profil (section 7) | Fermer et rouvrir la session. |
| L'écran de veille ne se lance pas | Première session d'un nouveau profil, ou activité détectée | Fermer et rouvrir la session ; vérifier `HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop` (`SCRNSAVE.EXE`, `ScreenSaveTimeOut`). |
| L'écran de veille affiche d'autres images | `EncryptedPIDL` incorrect, ou dossier local absent | Lancer `C:\Windows\System32\PhotoScreensaver.scr /s` pour un aperçu ; vérifier la valeur et la présence des images dans le dossier local. |
| Rien ne fonctionne sur une autre version de Windows | Format des valeurs codées différent | Régénérer les valeurs sur un poste de cette version (section 8). |
| Les images ne sont pas sur le poste | GPO ordinateur pas encore appliquée | `gpupdate /force` puis redémarrage ; `gpresult /scope computer /r`. |

---

## 10. Comparaison avec la méthode par scripts

| | Méthode par scripts ([README](README.md)) | Méthode sans script (ce document) |
|---|---|---|
| PowerShell sur les postes | Nécessaire | **Aucun** |
| Valeurs codées | Calculées sur chaque poste par les scripts | Relevées une fois, collées dans la GPO |
| Changement de chemin du dossier | Modifier le paramètre `-Dossier` | Régénérer les valeurs (section 8) |
| Autre version de Windows | S'adapte automatiquement | À valider sur un poste pilote |
| Réglages réappliqués si l'utilisateur les modifie | À l'ouverture de session suivante | À chaque actualisation des GPO |
| Journal de diagnostic | Oui (`%TEMP%\Diaporama.log`) | Non |

### Revenir en arrière

- Supprimer les 5 éléments Registre et l'élément Fichiers .ini de la GPO utilisateur (ou les passer en action **Supprimer** pour nettoyer les profils), puis remettre les paramètres de personnalisation à leur état initial.
- Supprimer l'élément Fichiers de la GPO ordinateur ; le dossier local peut être supprimé des postes par un élément « Dossier » en action Supprimer.
