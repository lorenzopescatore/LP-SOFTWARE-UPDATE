$ErrorActionPreference='Stop'
Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class TestWindow {
    public delegate bool EnumCallback(IntPtr hwnd,IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumCallback callback,IntPtr lParam);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr hwnd,EnumCallback callback,IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr hwnd);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr hwnd,out uint pid);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeout(IntPtr hwnd,uint msg,UIntPtr wParam,StringBuilder lParam,uint flags,uint timeout,out UIntPtr result);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hwnd,uint msg,IntPtr wParam,IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hwnd,int cmd);
    public static string Text(IntPtr hwnd) {
        var b=new StringBuilder(2048);UIntPtr result;
        SendMessageTimeout(hwnd,13,(UIntPtr)2048,b,2,500,out result);
        return b.ToString();
    }
    public static IntPtr[] Top(int id) {
        var a=new List<IntPtr>();EnumWindows((h,k)=>{uint p;GetWindowThreadProcessId(h,out p);if(p==id&&IsWindowVisible(h))a.Add(h);return true;},IntPtr.Zero);return a.ToArray();
    }
    public static IntPtr[] Children(IntPtr parent) {
        var a=new List<IntPtr>();EnumChildWindows(parent,(h,k)=>{if(IsWindowVisible(h))a.Add(h);return true;},IntPtr.Zero);return a.ToArray();
    }
    public static bool Click(IntPtr hwnd) {
        return IsWindowEnabled(hwnd)&&PostMessage(hwnd,0xF5,IntPtr.Zero,IntPtr.Zero);
    }
}
'@
function Find-WindowText($Handles,[string]$Expected) {
    foreach($h in $Handles) {
        if([TestWindow]::Text($h) -ceq $Expected) { return $h }
    }
    return [IntPtr]::Zero
}
function Wait-Until([scriptblock]$Condition,[int]$Seconds,[string]$Failure) {
    $end=[DateTime]::UtcNow.AddSeconds($Seconds)
    while([DateTime]::UtcNow -lt $end) {
        if (& $Condition) { return }
        Start-Sleep -Milliseconds 250
    }
    throw $Failure
}
$base=Join-Path $env:RUNNER_TEMP 'Aggiornamento PEC reale'
New-Item -ItemType Directory -Path $base | Out-Null
$exe=Join-Path $base 'LP_PEC_FACILE.exe'
$sha2='b9a7ebee5b546d560b5e708f3ef38677d79e88678e770b031a73bd64cd32ac42'
$sha3=$env:EXE_SHA
$toolScript=(Join-Path (Get-Location) 'pec-v3/prova-passaggio.py')
$manifest=Get-Content 'pec-v3/stable.json' -Raw | ConvertFrom-Json
$env:LP_PEC_NO_AUTO_SYNC='1'
$script:mainHandle=[IntPtr]::Zero
$script:offerHandle=[IntPtr]::Zero
$script:newApp=$null
$offerTitle='LP PEC FACILE '+[char]0x00b7+' Aggiornamenti'
$oldApp=$null
try {
    Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/lorenzopescatore/LP-SOFTWARE-UPDATE/releases/download/lp-pec-facile-v2/LP_PEC_FACILE.exe' -OutFile $exe -TimeoutSec 120
    if((Get-FileHash $exe -Algorithm SHA256).Hash -ne $sha2){throw 'Versione 2 diversa dal file pubblico collaudato'}
    $verifyRoot=Join-Path $base 'seed'
    New-Item -ItemType Directory $verifyRoot | Out-Null
    $report=Join-Path $verifyRoot 'result.json'
    $p=Start-Process -FilePath $exe -ArgumentList ('--root "{0}" --self-test "{1}"' -f $verifyRoot,$report) -PassThru -Wait
    if($p.ExitCode -ne 0 -or (Get-Content $report -Raw | ConvertFrom-Json).release -ne '2'){throw 'Avvio Versione 2 non verificato'}
    python $toolScript $base seed
    if($LASTEXITCODE -ne 0){throw 'Archivio di prova non pronto'}
    $tool=Join-Path $base 'LP_AGGIORNAMENTI/LP_PEC_AGGIORNA-2.exe'
    Wait-Until {
        $r = & $tool check | ConvertFrom-Json
        $LASTEXITCODE -eq 0 -and $r.version -ceq '3' -and $r.newer -eq $true -and $r.signature -ceq $manifest.signature
    } 150 'Versione 2 non riconosce il nuovo manifesto'
    Write-Host 'Collaudo reale: il componente distribuito con la Versione 2 riconosce la Versione 3 firmata.'
    $oldApp=Start-Process -FilePath $exe -WorkingDirectory $base -PassThru
    Wait-Until {
        $oldApp.Refresh()
        if($oldApp.HasExited){throw 'Versione 2 terminata prima della verifica'}
        $script:mainHandle=Find-WindowText ([TestWindow]::Top($oldApp.Id)) 'LP PEC FACILE'
        if($script:mainHandle -ne [IntPtr]::Zero){
            [void][TestWindow]::SetForegroundWindow($script:mainHandle)
            return $true
        }
        return $false
    } 60 'Finestra iniziale non disponibile'
    function Wait-Offer {
        Wait-Until {
            $script:offerHandle=Find-WindowText ([TestWindow]::Top($oldApp.Id)) $offerTitle
            if($script:offerHandle -ne [IntPtr]::Zero){return $true}
            [void][TestWindow]::SetForegroundWindow($script:mainHandle)
            return $false
        } 75 'Avviso automatico non comparso'
        $title=''+[char]0x00c8+' disponibile la Versione 3'
        if((Find-WindowText ([TestWindow]::Children($script:offerHandle)) $title) -eq [IntPtr]::Zero){
            throw 'Finestra di aggiornamento priva del numero corretto'
        }
    }
    Wait-Offer
    Write-Host 'Collaudo reale: avviso automatico della Versione 3 visualizzato.'
    $later=Find-WindowText ([TestWindow]::Children($script:offerHandle)) ('Pi'+[char]0x00f9+' tardi')
    if($later -eq [IntPtr]::Zero -or ![TestWindow]::Click($later)){throw 'Pulsante di rinvio non disponibile'}
    Wait-Until {
        (Find-WindowText ([TestWindow]::Top($oldApp.Id)) $offerTitle) -eq [IntPtr]::Zero
    } 20 'Rinvio non effettuato'
    if((Get-FileHash $exe -Algorithm SHA256).Hash -ne $sha2){throw 'Modifica EXE durante il rinvio'}
    Write-Host 'Collaudo reale: rinvio senza modifica del file EXE verificato.'
    $manual=Find-WindowText ([TestWindow]::Children($script:mainHandle)) 'Verifica aggiornamenti'
    if($manual -eq [IntPtr]::Zero -or ![TestWindow]::Click($manual)){throw 'Pulsante manuale non disponibile'}
    Wait-Offer
    # The normal user interface and the real embedded updater must do the work.
    $now=Find-WindowText ([TestWindow]::Children($script:offerHandle)) 'Scarica e aggiorna'
    if($now -eq [IntPtr]::Zero -or ![TestWindow]::Click($now)){throw 'Scarica e aggiorna non attivato'}
    Wait-Until {
        $oldApp.Refresh()
        if(!$oldApp.HasExited){return $false}
        try{return (Get-FileHash $exe -Algorithm SHA256).Hash -eq $sha3}catch{return $false}
    } 180 'Versione 3 non installata automaticamente'
    Wait-Until {
        foreach($candidate in (Get-Process LP_PEC_FACILE -ErrorAction SilentlyContinue)){
            if($candidate.Id -ne $oldApp.Id -and $candidate.Path -eq $exe){
                $h=Find-WindowText ([TestWindow]::Top($candidate.Id)) 'LP PEC FACILE'
                if($h -ne [IntPtr]::Zero -and (Find-WindowText ([TestWindow]::Children($h)) 'Versione 3') -ne [IntPtr]::Zero){
                    $script:newApp=$candidate
                    $script:mainHandle=$h
                    return $true
                }
            }
        }
        return $false
    } 75 'Versione 3 non riavviata'
    $backups=@(Get-ChildItem (Join-Path $base 'LP_AGGIORNAMENTI') -Filter 'LP_PEC_FACILE-v2-*.exe.bak')
    if($backups.Count -ne 1 -or (Get-FileHash $backups[0].FullName -Algorithm SHA256).Hash -ne $sha2){throw 'Copia di sicurezza non identica alla Versione 2'}
    [void][TestWindow]::PostMessage($script:mainHandle,0x10,[IntPtr]::Zero,[IntPtr]::Zero)
    if(!$script:newApp.WaitForExit(30000)){throw 'Chiusura della Versione 3 non riuscita'}
    python $toolScript $base verify
    if($LASTEXITCODE -ne 0){throw 'Conservazione degli archivi non verificata'}
    Write-Host 'Collaudo reale: Versione 2 aggiornata a 3, riavvio e backup identico, archivio EML e impostazioni integri.'
} finally {
    # Cleanup only processes of this installation in the ephemeral test runner.
    Get-Process LP_PEC_FACILE -ErrorAction SilentlyContinue | Where-Object {$_.Path -eq $exe} | Stop-Process -Force -ErrorAction SilentlyContinue
}
