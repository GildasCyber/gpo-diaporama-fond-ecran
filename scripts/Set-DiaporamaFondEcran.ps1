<#
.SYNOPSIS
  Active le diaporama natif de fond d'ecran Windows pour l'utilisateur connecte.
.DESCRIPTION
  Il n'existe pas de parametre GPO natif pour un diaporama (la strategie
  "Papier peint du Bureau" n'accepte qu'UNE image). Ce script utilise
  l'interface COM officielle de Windows IDesktopWallpaper (SetSlideshow /
  SetSlideshowOptions), celle qu'utilise Parametres > Personnalisation >
  Arriere-plan > Diaporama. A executer DANS LA SESSION de l'utilisateur
  (script d'ouverture de session GPO), pas en SYSTEM.
.PARAMETER Dossier
  Dossier LOCAL contenant les images (jpg/png). Local conseille : le
  diaporama Windows doit pouvoir lire les images a tout moment.
.PARAMETER IntervalleMinutes
  Temps entre deux images.
.EXAMPLE
  powershell.exe -ExecutionPolicy Bypass -File Set-DiaporamaFondEcran.ps1 -Dossier C:\ProgramData\Diaporama\FondsEcran -IntervalleMinutes 1
#>
param(
    [string]$Dossier = 'C:\ProgramData\Diaporama\FondsEcran',
    [int]$IntervalleMinutes = 10,
    [switch]$Aleatoire
)

$journal = Join-Path $env:TEMP 'Diaporama.log'
function Log($m) {
    # Les deux scripts s'executent en parallele a l'ouverture de session et
    # partagent ce journal : on reessaie si le fichier est momentanement verrouille.
    $ligne = "$(Get-Date -Format s) $m"
    for ($i = 0; $i -lt 10; $i++) {
        try { [IO.File]::AppendAllText($journal, $ligne + "`r`n"); return }
        catch { Start-Sleep -Milliseconds 200 }
    }
}

if (-not (Test-Path $Dossier)) { Log "ERREUR dossier introuvable : $Dossier"; exit 1 }
$images = Get-ChildItem $Dossier -File | Where-Object Extension -in '.jpg','.jpeg','.png','.bmp'
if ($images.Count -lt 2) { Log "ERREUR il faut au moins 2 images dans $Dossier"; exit 1 }

$code = @'
using System;
using System.Runtime.InteropServices;

namespace DiaporamaGPO {
  [ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"),
   InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  public interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    uint GetMonitorDevicePathCount();
    void GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID, out long rect1, out long rect2);
    void SetBackgroundColor(uint color);
    uint GetBackgroundColor();
    void SetPosition(int position);
    int GetPosition();
    void SetSlideshow(IntPtr items);
    IntPtr GetSlideshow();
    void SetSlideshowOptions(int options, uint slideshowTick);
    void GetSlideshowOptions(out int options, out uint slideshowTick);
    void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)] string monitorID, int direction);
    int GetStatus();
    void Enable([MarshalAs(UnmanagedType.Bool)] bool enable);
  }

  [ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")]
  public class DesktopWallpaperClass { }

  public static class Diaporama {
    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, out IntPtr ppv);
    [DllImport("shell32.dll", PreserveSig = false)]
    static extern void SHCreateShellItemArrayFromShellItem(IntPtr psi, ref Guid riid, out IntPtr ppv);

    public static void Activer(string dossier, uint intervalleMs, bool aleatoire) {
      Guid iidItem  = new Guid("43826d1e-e718-42ee-bc55-a1e261c37bfe"); // IShellItem
      Guid iidArray = new Guid("b63ea76d-1f85-456f-a19c-48159efa858b"); // IShellItemArray
      IntPtr item, array;
      SHCreateItemFromParsingName(dossier, IntPtr.Zero, ref iidItem, out item);
      SHCreateShellItemArrayFromShellItem(item, ref iidArray, out array);
      var dw = (IDesktopWallpaper)new DesktopWallpaperClass();
      dw.SetPosition(4);                                  // 4 = Remplir (Fill)
      dw.SetSlideshow(array);                             // dossier source du diaporama
      dw.SetSlideshowOptions(aleatoire ? 1 : 0, intervalleMs); // 1 = ordre aleatoire
      Marshal.Release(array); Marshal.Release(item);
    }
  }
}
'@

try {
    if (-not ('DiaporamaGPO.Diaporama' -as [type])) { Add-Type -TypeDefinition $code -Language CSharp }
    [DiaporamaGPO.Diaporama]::Activer($Dossier, [uint32]($IntervalleMinutes * 60000), [bool]$Aleatoire)
    Log "OK diaporama active : $Dossier, $($images.Count) images, $IntervalleMinutes min, aleatoire=$([bool]$Aleatoire)"
} catch {
    Log "ERREUR $($_.Exception.Message)"
    exit 1
}
