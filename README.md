# Diaporama de fonds d'écran et d'écran de veille par GPO

Faire défiler en boucle une série d'images sur les postes Windows 10/11 d'un domaine Active Directory, à deux endroits :

- le **fond d'écran** du Bureau ;
- l'**écran de veille** (après une période d'inactivité).

Aucun paramètre GPO natif ne le permet : « Papier peint du Bureau » n'accepte qu'une seule image, et « Forcer un écran de veille spécifique » ne permet pas de choisir un dossier d'images. La méthode active donc par GPO deux fonctions **déjà intégrées à Windows** :

- le diaporama du Bureau (Paramètres > Personnalisation > Arrière-plan > Diaporama), via l'interface Microsoft documentée [IDesktopWallpaper](https://learn.microsoft.com/windows/win32/api/shobjidl_core/nn-shobjidl_core-idesktopwallpaper) ;
- l'écran de veille **Photos** (`PhotoScreensaver.scr`, livré avec Windows).

## Contenu

| Fichier | Rôle |
|---|---|
| [`docs/Guide_Diaporama_FondEcran_EcranVeille_GPO.docx`](docs/Guide_Diaporama_FondEcran_EcranVeille_GPO.docx) | Mode opératoire complet, pas à pas |
| [`scripts/Set-DiaporamaFondEcran.ps1`](scripts/Set-DiaporamaFondEcran.ps1) | Script d'ouverture de session : active le diaporama du fond d'écran |
| [`scripts/Set-DiaporamaEcranVeille.ps1`](scripts/Set-DiaporamaEcranVeille.ps1) | Script d'ouverture de session : indique à l'écran de veille Photos le dossier d'images |

## La procédure en résumé

Droits administrateur du domaine (ou délégués) requis.

1. **Déposer** les images dans `\\<domaine>\NETLOGON\FondsEcran\` et les deux scripts dans `\\<domaine>\NETLOGON\Scripts\`.
2. **GPO ordinateur** (OU des postes) :
   - préférences « Fichiers » : copier les images vers `C:\ProgramData\Diaporama\FondsEcran` et les scripts vers `C:\ProgramData\Diaporama\Scripts` ;
   - « Configurer le délai du script d'ouverture de session » = Activé, 0 minute.
3. **GPO utilisateur** (OU des utilisateurs) :
   - « Papier peint du Bureau » = Non configuré ;
   - « Empêcher la modification de l'arrière-plan du Bureau » = Activé ;
   - « Activer l'écran de veille » = Activé, « Forcer un écran de veille spécifique » = `PhotoScreensaver.scr`, délai et mot de passe selon le besoin ;
   - Scripts > Ouverture de session > onglet **Scripts** (pas « Scripts PowerShell »), deux entrées `powershell.exe` :

     ```
     -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\ProgramData\Diaporama\Scripts\Set-DiaporamaEcranVeille.ps1" -Dossier "C:\ProgramData\Diaporama\FondsEcran" -Vitesse 1 -Aleatoire
     -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "C:\ProgramData\Diaporama\Scripts\Set-DiaporamaFondEcran.ps1" -Dossier "C:\ProgramData\Diaporama\FondsEcran" -IntervalleMinutes 10 -Aleatoire
     ```
4. **Application** automatique à la prochaine ouverture de session des utilisateurs.

Le détail (justifications, dépannage, exploitation, retour arrière) est dans le [guide](docs/Guide_Diaporama_FondEcran_EcranVeille_GPO.docx).

## Paramètres des scripts

| Script | Paramètre | Défaut | Description |
|---|---|---|---|
| Set-DiaporamaFondEcran.ps1 | `-Dossier` | `C:\ProgramData\Diaporama\FondsEcran` | Dossier local des images |
| | `-IntervalleMinutes` | `10` | Temps entre deux images |
| | `-Aleatoire` | désactivé | Ordre aléatoire |
| Set-DiaporamaEcranVeille.ps1 | `-Dossier` | `C:\ProgramData\Diaporama\FondsEcran` | Dossier local des images |
| | `-Vitesse` | `1` | 0 lent, 1 moyen, 2 rapide |
| | `-Aleatoire` | désactivé | Ordre aléatoire |

Chaque exécution écrit une ligne dans `%TEMP%\Diaporama.log` (journal propre à chaque utilisateur).

## Téléchargement

Récupérer les fichiers depuis ce dépôt (bouton **Code > Download ZIP**, ou `git clone`) plutôt que de recopier le code : un copier-coller peut altérer les scripts. Après téléchargement : `Unblock-File .\scripts\Set-Diaporama*.ps1`.

## Environnement testé

Windows 11 24H2/25H2, domaine Windows Server 2025.
