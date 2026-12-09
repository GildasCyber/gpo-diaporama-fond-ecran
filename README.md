# Diaporama de fonds d'écran et d'écran de veille par GPO

Mode opératoire pour faire défiler en boucle une série d'images sur les postes Windows d'un domaine Active Directory, en **fond d'écran** et en **écran de veille**.

Le résultat s'applique aux postes à la prochaine ouverture de session des utilisateurs. Testé sur Windows 11 (24H2/25H2), domaine Windows Server 2025.

> **PowerShell bloqué sur les postes ?** Une variante **sans aucun script**, uniquement par préférences GPO, est décrite dans [SANS-SCRIPT.md](SANS-SCRIPT.md).

> **Droits requis :** un compte disposant des droits administrateur du domaine (ou délégués) pour écrire dans le partage de dépôt (NETLOGON par défaut), créer ou modifier des GPO, et les lier aux OU.

## Sommaire

1. [Objectif et principe](#1-objectif-et-principe)
2. [Prérequis](#2-prérequis)
3. [Étape 1 : déposer les fichiers sur le partage](#3-étape-1--déposer-les-fichiers-sur-le-partage)
4. [Étape 2 : GPO ordinateur (copie locale)](#4-étape-2--gpo-ordinateur-copie-locale)
5. [Étape 3 : GPO utilisateur (écran de veille et fond d'écran)](#5-étape-3--gpo-utilisateur-écran-de-veille-et-fond-décran)
6. [Application et validation](#6-application-et-validation)
7. [Dépannage](#7-dépannage)
8. [Exploitation](#8-exploitation)

---

## 1. Objectif et principe

### Le besoin

Faire défiler en boucle une série d'images sur les postes de travail, à deux endroits : le **fond d'écran** du Bureau et l'**écran de veille** (affiché après une période d'inactivité). Le déploiement doit se faire par stratégie de groupe (GPO), sans intervention sur les postes.

### La limite des GPO

Les modèles d'administration fournis par Microsoft ne proposent aucun paramètre de diaporama :

- le paramètre « **Papier peint du Bureau** » (Configuration utilisateur > Modèles d'administration > Bureau > Bureau) n'accepte qu'**un seul fichier** image ;
- le paramètre « **Forcer un écran de veille spécifique** » choisit l'écran de veille à utiliser, mais ne permet pas d'indiquer le **dossier d'images** qu'il doit afficher.

Une GPO seule ne permet donc qu'une image fixe. Ce constat est confirmé sur le site d'assistance de Microsoft, Microsoft Q&A (voir les [références](#références-microsoft)).

### La solution retenue : des fonctions natives de Windows

La méthode n'ajoute aucun logiciel. Elle active, par GPO, deux fonctions déjà présentes dans Windows 10 et 11 :

- le **diaporama du Bureau**, disponible pour tout utilisateur dans Paramètres > Personnalisation > Arrière-plan > Diaporama. Microsoft le rend pilotable par programme grâce à l'interface officielle et documentée **IDesktopWallpaper** (méthodes `SetSlideshow` et `SetSlideshowOptions`) ;
- l'**écran de veille Photos** (fichier `PhotoScreensaver.scr`, livré avec Windows), qui fait défiler les images d'un dossier. Il mémorise ce dossier dans le registre de l'utilisateur (valeur `EncryptedPIDL`).

Pour la partie que la GPO ne sait pas faire (choisir le dossier, activer le diaporama), deux courts scripts PowerShell, fournis dans le dossier [`scripts/`](scripts/), appellent ces fonctions dans la session de l'utilisateur. Ils sont lancés par le mécanisme standard des **scripts d'ouverture de session** des GPO. Tout le reste utilise des fonctions classiques des GPO : préférences « Fichiers » et modèles d'administration. La méthode a été testée sur une maquette Active Directory avant la rédaction de ce guide.

Le déploiement repose sur trois briques :

| Brique | Rôle | Moyen |
|---|---|---|
| 1. Copie des images | Mettre les images dans un dossier local sur chaque poste (les diaporamas lisent un dossier local). | GPO ordinateur : préférence « Fichiers » |
| 2. Écran de veille | Imposer l'écran de veille natif « Photos » et lui indiquer le dossier d'images. | GPO utilisateur : modèles d'administration + script d'ouverture de session |
| 3. Fond d'écran | Activer le diaporama natif du Bureau (celui de Paramètres > Personnalisation > Arrière-plan > Diaporama). | GPO utilisateur : script d'ouverture de session |

### La procédure en résumé

1. **Déposer** les images et les deux scripts sur un partage lisible par tous les postes (NETLOGON).
2. **GPO ordinateur** (OU des postes) : copier les images et les scripts dans un dossier local de chaque poste, et ramener à 0 le délai des scripts d'ouverture de session.
3. **GPO utilisateur** (OU des utilisateurs) : laisser « Papier peint du Bureau » non configuré, imposer l'écran de veille Photos (délai, mot de passe), bloquer la modification de l'arrière-plan, et lancer les deux scripts à l'ouverture de session : l'un indique à l'écran de veille le dossier d'images, l'autre active le diaporama du fond d'écran.
4. **Application** : automatique à la prochaine ouverture de session des utilisateurs ; confirmation par l'équipe sur site.

### Références Microsoft

- [IDesktopWallpaper::SetSlideshow](https://learn.microsoft.com/windows/win32/api/shobjidl_core/nf-shobjidl_core-idesktopwallpaper-setslideshow) (documentation officielle de l'interface)
- [Diaporama de fond d'écran par GPO non pris en charge](https://learn.microsoft.com/answers/questions/924732) (Microsoft Q&A)
- Paramètres de stratégie de groupe « Personnalisation » (écran de veille) : modèles d'administration Windows, Configuration utilisateur > Panneau de configuration > Personnalisation

---

## 2. Prérequis

- **Images** : les images fournies, au format JPG ou PNG. Conseil : résolution identique à celle des écrans (ex. 1920×1080).
- **Scripts** : [`Set-DiaporamaFondEcran.ps1`](scripts/Set-DiaporamaFondEcran.ps1) et [`Set-DiaporamaEcranVeille.ps1`](scripts/Set-DiaporamaEcranVeille.ps1), dans le dossier [`scripts/`](scripts/) de ce dépôt.
- **Valeurs à décider avant de commencer** (choix du demandeur) : intervalle de changement du fond d'écran (en minutes), délai avant l'écran de veille (en secondes), protection par mot de passe à la sortie de la veille (oui/non).
- **Repérer les GPO concernées** : la GPO utilisateur qui gère déjà le fond d'écran / l'écran de veille (s'il y en a une), et une GPO liée à l'OU des postes de travail. À défaut, en créer de nouvelles (voir étapes 2 et 3).

Dans ce guide, les chemins suivants sont utilisés à titre d'exemple. Images et scripts sont rangés dans deux sous-dossiers distincts, pour que la copie des images n'emporte pas les scripts et pour ne pas se mêler aux scripts déjà présents dans NETLOGON. Les images sont copiées en local, dans `C:\ProgramData` (dossier commun à tous les utilisateurs du poste, non modifiable par eux), afin que les diaporamas fonctionnent même si le réseau est lent ou indisponible. Ces chemins peuvent être adaptés à l'organisation ; le dossier local des images doit alors être le même à deux endroits : la destination de la copie (étape 2, élément 1) et le paramètre `-Dossier` des deux scripts (étape 3). Les scripts eux-mêmes n'ont pas à être modifiés.

| Élément | Chemin utilisé dans ce guide |
|---|---|
| Dépôt réseau des images | `\\<domaine>\NETLOGON\FondsEcran\` |
| Dépôt réseau des scripts | `\\<domaine>\NETLOGON\Scripts\` |
| Dossier local des images (sur chaque poste) | `C:\ProgramData\Diaporama\FondsEcran` |
| Scripts locaux (sur chaque poste) | `C:\ProgramData\Diaporama\Scripts\` |

Remplacer `<domaine>` par le nom DNS du domaine (ex. `contoso.local`). Utiliser le nom du domaine plutôt que le nom d'un contrôleur de domaine : le chemin reste disponible même si un DC est arrêté.

---

## 3. Étape 1 : déposer les fichiers sur le partage

NETLOGON est un partage présent sur chaque contrôleur de domaine, répliqué automatiquement entre eux et lisible par tous les utilisateurs et ordinateurs du domaine. Les commandes suivantes se lancent dans un **PowerShell exécuté en tant qu'administrateur**.

1. **Créer les deux dossiers** sur le partage :

   ```powershell
   New-Item -ItemType Directory \\<domaine>\NETLOGON\FondsEcran, \\<domaine>\NETLOGON\Scripts
   ```

2. **Déposer les images** dans le dossier `FondsEcran` (adapter le chemin source) :

   ```powershell
   Copy-Item C:\Temp\Images\* \\<domaine>\NETLOGON\FondsEcran\
   ```

3. **Récupérer les deux scripts** depuis ce dépôt (bouton **Code > Download ZIP**, ou `git clone`), par exemple dans `C:\Temp`, puis lever le blocage que Windows applique aux fichiers téléchargés :

   ```powershell
   Unblock-File C:\Temp\Set-Diaporama*.ps1
   ```

   Utiliser les fichiers du dépôt plutôt que de recopier leur code, pour éviter toute altération lors d'un copier-coller.

4. **Déposer les scripts** dans le dossier `Scripts` (adapter le chemin source) :

   ```powershell
   Copy-Item C:\Temp\Set-Diaporama*.ps1 \\<domaine>\NETLOGON\Scripts\
   ```

5. **Vérifier** le contenu des deux dossiers :

   ```powershell
   Get-ChildItem \\<domaine>\NETLOGON\FondsEcran, \\<domaine>\NETLOGON\Scripts
   ```

   Résultat attendu : les images dans `FondsEcran`, les deux fichiers `.ps1` dans `Scripts`.

---

## 4. Étape 2 : GPO ordinateur (copie locale)

Dans la console **Gestion des stratégies de groupe** (GPMC), modifier une GPO liée à l'OU des **postes de travail** (ou en créer une : clic droit sur l'OU > « Créer un objet GPO dans ce domaine, et le lier ici »). La copie se fait côté ordinateur car elle s'exécute avec le compte SYSTEM, qui a le droit d'écrire dans `C:\ProgramData`.

**Configuration ordinateur > Préférences > Paramètres Windows > Fichiers > Nouveau > Fichier** — créer trois éléments, tous en action **Remplacer** :

| Élément | Source | Destination |
|---|---|---|
| 1. Images | `\\<domaine>\NETLOGON\FondsEcran\*` | `C:\ProgramData\Diaporama\FondsEcran` |
| 2. Script fond d'écran | `\\<domaine>\NETLOGON\Scripts\Set-DiaporamaFondEcran.ps1` | `C:\ProgramData\Diaporama\Scripts\Set-DiaporamaFondEcran.ps1` |
| 3. Script écran de veille | `\\<domaine>\NETLOGON\Scripts\Set-DiaporamaEcranVeille.ps1` | `C:\ProgramData\Diaporama\Scripts\Set-DiaporamaEcranVeille.ps1` |

> **Pourquoi « Remplacer » et non « Mettre à jour » :** « Mettre à jour » crée le fichier s'il est absent, mais ne réécrit pas un fichier déjà présent sur le poste. Une nouvelle version d'un script, ou une image modifiée sous le même nom, ne serait alors jamais redistribuée. « Remplacer » recopie les fichiers à chaque actualisation des GPO.

**Configuration ordinateur > Stratégies > Modèles d'administration > Système > Stratégie de groupe** :

| Paramètre | Valeur | Pourquoi |
|---|---|---|
| Configurer le délai du script d'ouverture de session | **Activé**, **0** minute | Sans ce réglage, Windows attend 5 minutes après l'ouverture de session avant de lancer les scripts. |

---

## 5. Étape 3 : GPO utilisateur (écran de veille et fond d'écran)

Modifier la GPO **utilisateur** qui gère déjà le fond d'écran / l'écran de veille, ou créer une GPO liée à l'OU contenant les **comptes utilisateurs**. Tous les réglages ci-dessous sont dans **Configuration utilisateur** (et non Configuration ordinateur : le dossier « Personnalisation » existe aux deux endroits, mais l'écran de veille n'est que côté utilisateur).

### 5.1 Modèles d'administration

Chemin : **Configuration utilisateur > Stratégies > Modèles d'administration > Panneau de configuration > Personnalisation**, sauf mention contraire.

| Paramètre | Valeur | Pourquoi |
|---|---|---|
| Bureau > Bureau > **Papier peint du Bureau** | **Non configuré** | S'il est activé, il impose une image fixe et écrase le diaporama à chaque ouverture de session et actualisation des GPO. |
| Empêcher la modification de l'arrière-plan du Bureau | Activé | Empêche l'utilisateur de désactiver le diaporama (n'empêche pas le script). |
| Activer l'écran de veille | Activé | |
| Forcer un écran de veille spécifique | Activé : `PhotoScreensaver.scr` | Écran de veille natif qui fait défiler les images d'un dossier (fichier situé dans `C:\Windows\System32`, le nom suffit). |
| Dépassement du délai d'expiration de l'écran de veille | Activé : **délai choisi, en secondes** (ex. 600 = 10 min) | |
| Protéger l'écran de veille par mot de passe | Selon le choix du demandeur | Recommandé : verrouille la session à la sortie de la veille. |

### 5.2 Scripts d'ouverture de session (écran de veille et fond d'écran)

L'écran de veille Photos mémorise son dossier d'images dans le registre de chaque utilisateur, sous une valeur codée (`EncryptedPIDL`) qui ne peut pas être saisie à la main. Le script `Set-DiaporamaEcranVeille.ps1` la calcule sur le poste à l'ouverture de session et l'écrit, avec la vitesse et l'ordre de défilement. Le script `Set-DiaporamaFondEcran.ps1` active le diaporama du fond d'écran.

Chemin : **Configuration utilisateur > Stratégies > Paramètres Windows > Scripts > Ouverture de session > onglet Scripts > Ajouter**.

> **Attention à l'onglet :** utiliser l'onglet **Scripts** (le premier), **pas** l'onglet « Scripts PowerShell ». On lance ici le programme `powershell.exe` avec des paramètres ; l'onglet « Scripts PowerShell » attend directement un fichier `.ps1` et les scripts ne s'exécuteraient pas. Ajouter **deux entrées**, une par script.

**Entrée 1 : écran de veille**

- Nom du script :

  ```
  powershell.exe
  ```

- Paramètres du script :

  ```
  -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\ProgramData\Diaporama\Scripts\Set-DiaporamaEcranVeille.ps1" -Dossier "C:\ProgramData\Diaporama\FondsEcran" -Vitesse 1 -Aleatoire
  ```

**Entrée 2 : fond d'écran** (remplacer `<N>` par l'intervalle choisi, en minutes)

- Nom du script :

  ```
  powershell.exe
  ```

- Paramètres du script :

  ```
  -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\ProgramData\Diaporama\Scripts\Set-DiaporamaFondEcran.ps1" -Dossier "C:\ProgramData\Diaporama\FondsEcran" -IntervalleMinutes <N> -Aleatoire
  ```

Valider les fenêtres par **OK**.

| Paramètre | Rôle |
|---|---|
| `-Dossier` | Dossier local des images, **identique** à la destination de l'élément 1 de l'étape 2. |
| `-Vitesse` | Vitesse de défilement de l'écran de veille : 0 lent, 1 moyen, 2 rapide. |
| `-IntervalleMinutes` | Intervalle de changement du fond d'écran, en minutes. |
| `-Aleatoire` | Ordre aléatoire. Retirer pour un défilement dans l'ordre alphabétique des fichiers. |

Le script du fond d'écran appelle l'interface Windows officielle `IDesktopWallpaper` (la même que Paramètres > Arrière-plan > Diaporama). Les deux scripts tournent dans la session de l'utilisateur, car fond d'écran et écran de veille sont propres à chaque utilisateur. `-ExecutionPolicy Bypass` garantit leur exécution même si la stratégie d'exécution PowerShell du poste est restrictive. Chaque script écrit une ligne dans le journal `%TEMP%\Diaporama.log` de l'utilisateur.

---

## 6. Application et validation

Rien n'est à faire sur les postes. Les réglages s'appliquent automatiquement :

- **Images et scripts** : copiés sur les postes à la prochaine actualisation des GPO ordinateur (au démarrage, ou en arrière-plan sous 90 à 120 minutes).
- **Diaporamas** : actifs à la prochaine **ouverture de session** de chaque utilisateur. Un utilisateur qui se connecte avant l'arrivée des images sur son poste sera pris en compte à sa connexion suivante.

La confirmation se fait par les équipes sur site (retour dans le ticket). Points à faire constater sur un poste après ouverture de session :

1. Le fond d'écran change après l'intervalle choisi.
2. Après le délai d'inactivité, l'écran de veille fait défiler les images.
3. En cas de problème : transmettre le contenu de `%TEMP%\Diaporama.log` (une ligne « OK » par script attendue à l'heure de l'ouverture de session) et le résultat de :

   ```powershell
   gpresult /r /scope user
   ```

### Le journal de diagnostic

Les deux scripts tiennent un petit journal texte. Il n'est pas créé par Windows : c'est le script lui-même qui l'écrit, et qui crée le fichier automatiquement lors de sa première exécution.

- **Emplacement** : `%TEMP%\Diaporama.log`, c'est-à-dire `C:\Users\<utilisateur>\AppData\Local\Temp\Diaporama.log`. Chaque utilisateur a son propre journal.
- **Contenu** : une ligne par script et par ouverture de session, horodatée. Exemple :

  ```
  2026-12-09T12:32:25 OK diaporama active : C:\ProgramData\Diaporama\FondsEcran, 3 images, 10 min, aleatoire=True
  2026-12-09T12:32:25 [veille] OK ecran de veille Photos -> C:\ProgramData\Diaporama\FondsEcran (vitesse 1, aleatoire=True)
  ```

  En cas d'échec, la ligne contient `ERREUR` suivi de la cause.
- **Taille** : quelques octets par jour, sans entretien. Le nettoyage automatique de Windows peut vider le dossier Temp ; le fichier est alors recréé à la connexion suivante.

---

## 7. Dépannage

| Symptôme | Cause probable | Vérification / correction |
|---|---|---|
| « Accès refusé » en écrivant dans NETLOGON (la lecture fonctionne) | L'Explorateur tourne sans élévation (UAC) : Admins du domaine filtré du jeton | Copier depuis un PowerShell « Exécuter en tant qu'administrateur », ou en local sur un DC dans `C:\Windows\SYSVOL\domain\scripts`. |
| Les images ne sont pas sur le poste | GPO ordinateur pas encore appliquée | `gpupdate /force` puis redémarrage ; `gpresult /scope computer /r`. |
| Le fond ne change pas, aucune ligne dans le journal | Script placé dans l'onglet « Scripts PowerShell », ou erreur dans les paramètres | Vérifier le fichier `scripts.ini` de la GPO (`SYSVOL\…\Policies\{GUID}\User\Scripts`) : il doit contenir `0CmdLine=powershell.exe`. Journal d'événements Microsoft-Windows-GroupPolicy/Operational : ID 4018/5018 (script lancé) et 7018 (échec). |
| Le fond change seulement 5 min après la connexion | Délai du script non appliqué | Vérifier `AsyncScriptDelay = 0` dans `HKLM\SOFTWARE\Policies\Microsoft\Windows\System`. |
| Ligne « ERREUR » dans le journal | Dossier d'images absent ou vide sur le poste | Lire le message ; vérifier `C:\ProgramData\Diaporama\FondsEcran`. |
| Image fixe qui revient | Une GPO impose « Papier peint du Bureau » | `gpresult /h rapport.html` : repérer la GPO gagnante et passer ce paramètre à Non configuré. |
| L'écran de veille ne se lance pas | Réglages lus seulement à l'ouverture de session | Fermer/rouvrir la session ; vérifier `HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop` (`SCRNSAVE.EXE`, `ScreenSaveTimeOut`). |
| L'écran de veille affiche d'autres images | Script de l'écran de veille non exécuté | Vérifier dans le journal la ligne « [veille] OK » et l'entrée correspondante dans `scripts.ini`. |

---

## 8. Exploitation

### Changer ou ajouter des images

Déposer les nouvelles images dans `\\<domaine>\NETLOGON\FondsEcran\` (PowerShell administrateur). Elles sont copiées sur les postes à la prochaine actualisation des GPO ordinateur (une image modifiée sous le même nom est elle aussi recopiée, grâce à l'action « Remplacer »). Pour retirer une image des postes, la supprimer du partage **et** ajouter un élément « Fichiers » en action **Supprimer** : la copie ne supprime jamais les fichiers locaux absents du partage.

### Modifier l'intervalle ou le délai

Fond d'écran : modifier `-IntervalleMinutes` dans les paramètres du script (étape 3). Écran de veille : modifier « Dépassement du délai d'expiration » (et `-Vitesse` pour la vitesse de défilement). Effet à la prochaine ouverture de session.

### Revenir en arrière

- Supprimer les deux scripts d'ouverture de session de la GPO utilisateur.
- Remettre « Papier peint du Bureau » et l'écran de veille à leur configuration d'origine (penser à noter la configuration initiale avant de commencer, ou faire un `Backup-GPO`).
- Supprimer les éléments « Fichiers » de la GPO ordinateur ; le dossier `C:\ProgramData\Diaporama` peut être supprimé des postes par un élément « Dossier » en action Supprimer.
