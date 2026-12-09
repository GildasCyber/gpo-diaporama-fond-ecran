<#
.SYNOPSIS
  Pointe l'ecran de veille natif "Photos" (PhotoScreensaver.scr) sur un dossier d'images.
.DESCRIPTION
  La GPO "Forcer un ecran de veille specifique" choisit le .scr, mais pas le
  dossier d'images. Ce dossier est stocke par utilisateur dans :
    HKCU\Software\Microsoft\Windows Photo Viewer\Slideshow\Screensaver
      EncryptedPIDL (REG_SZ) = PIDL du dossier encode en Base64 (pas un vrai chiffrement)
      Speed   (DWORD) = 0 lent, 1 moyen, 2 rapide
      Shuffle (DWORD) = 1 ordre aleatoire
  Ce script calcule le PIDL du dossier sur le poste (au lieu de le recopier
  depuis un poste modele) et ecrit ces valeurs. A executer dans la session
  de l'utilisateur (script d'ouverture de session GPO).
#>
param(
    [string]$Dossier = 'C:\ProgramData\Diaporama\FondsEcran',
    [ValidateSet(0,1,2)][int]$Vitesse = 1,
    [switch]$Aleatoire
)

$journal = Join-Path $env:TEMP 'Diaporama.log'
function Log($m) {
    # Les deux scripts s'executent en parallele a l'ouverture de session et
    # partagent ce journal : on reessaie si le fichier est momentanement verrouille.
    $ligne = "$(Get-Date -Format s) [veille] $m"
    for ($i = 0; $i -lt 10; $i++) {
        try { [IO.File]::AppendAllText($journal, $ligne + "`r`n"); return }
        catch { Start-Sleep -Milliseconds 200 }
    }
}

if (-not (Test-Path $Dossier)) { Log "ERREUR dossier introuvable : $Dossier"; exit 1 }

$code = @'
using System;
using System.Runtime.InteropServices;
namespace DiaporamaGPO {
  public static class Pidl {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern int SHParseDisplayName(string name, IntPtr pbc, out IntPtr ppidl, uint sfgaoIn, out uint psfgaoOut);
    [DllImport("shell32.dll")] static extern uint ILGetSize(IntPtr pidl);
    [DllImport("shell32.dll")] static extern void ILFree(IntPtr pidl);
    public static string Base64(string chemin) {
      IntPtr pidl; uint o;
      int hr = SHParseDisplayName(chemin, IntPtr.Zero, out pidl, 0, out o);
      if (hr != 0) Marshal.ThrowExceptionForHR(hr);
      try {
        byte[] b = new byte[ILGetSize(pidl)];
        Marshal.Copy(pidl, b, 0, b.Length);
        return Convert.ToBase64String(b);
      } finally { ILFree(pidl); }
    }
  }
}
'@

try {
    if (-not ('DiaporamaGPO.Pidl' -as [type])) { Add-Type -TypeDefinition $code -Language CSharp }
    $cle = 'HKCU:\Software\Microsoft\Windows Photo Viewer\Slideshow\Screensaver'
    New-Item -Path $cle -Force | Out-Null
    Set-ItemProperty $cle -Name EncryptedPIDL -Value ([DiaporamaGPO.Pidl]::Base64($Dossier)) -Type String
    Set-ItemProperty $cle -Name Speed   -Value $Vitesse -Type DWord
    Set-ItemProperty $cle -Name Shuffle -Value ([int][bool]$Aleatoire) -Type DWord
    Log "OK ecran de veille Photos -> $Dossier (vitesse $Vitesse, aleatoire=$([bool]$Aleatoire))"
} catch {
    Log "ERREUR $($_.Exception.Message)"
    exit 1
}
