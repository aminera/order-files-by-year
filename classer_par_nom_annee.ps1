param(
    [Parameter(Mandatory = $true)]
    [string]$Path,                   # Dossier à organiser

    [switch]$Recurse,                # Inclure les sous-dossiers
    [switch]$WhatIf,                 # Simulation (n'exécute pas les déplacements)
    [string]$UnknownFolder = ""      # Si fourni, déplace les noms sans date vers ce sous-dossier (ex: "SansDate")
)

function Get-YearFromName {
    param([string]$Name)

    # 1) Motifs "année d'abord" (évite ambigüités)
    $patterns = @(
        # AAAAMMJJ_HHMMSS ou AAAAMMJJ
        '^(?<y>20\d{2}|19\d{2})(?<m>\d{2})(?<d>\d{2})(?:[_-]?\d{6})?$',
        # YYYY-MM-DD[...]
        '^(?:.*?)(?<y>20\d{2}|19\d{2})[-_\.](?<m>\d{2})[-_\.](?<d>\d{2})(?:\D|$)',
        # YYYY_MM_DD
        '(?<y>20\d{2}|19\d{2})[_\.](?<m>\d{2})[_\.](?<d>\d{2})',
        # Formats fréquents WhatsApp/Android : IMG-YYYYMMDD-...
        'IMG[-_](?<y>20\d{2}|19\d{2})(?<m>\d{2})(?<d>\d{2})',
        # YYYY.MM.DD
        '(?<y>20\d{2}|19\d{2})\.(?<m>\d{2})\.(?<d>\d{2})'
    )

    foreach ($p in $patterns) {
        $m = [regex]::Match($Name, $p, 'IgnoreCase')
        if ($m.Success) {
            return [int]$m.Groups['y'].Value
        }
    }

    # 2) Motifs "jour/mois/année" (DD-MM-YYYY, DD_MM_YYYY, DD.MM.YYYY)
    $patternsDMY = @(
        '(?<d>\b\d{2})[-_\.](?<m>\d{2})[-_\.](?<y>20\d{2}|19\d{2})\b'
    )
    foreach ($p in $patternsDMY) {
        $m = [regex]::Match($Name, $p, 'IgnoreCase')
        if ($m.Success) {
            return [int]$m.Groups['y'].Value
        }
    }

    # 3) Dernier recours : première année sur 4 chiffres dans 1900–2099
    $yearHit = [regex]::Match($Name, '(?<y>19\d{2}|20\d{2})')
    if ($yearHit.Success) {
        return [int]$yearHit.Groups['y'].Value
    }

    return $null
}

function Ensure-Dir {
    param([string]$Dir)
    if (-not (Test-Path -LiteralPath $Dir)) {
        New-Item -ItemType Directory -Path $Dir | Out-Null
    }
}

if (-not (Test-Path -LiteralPath $Path)) {
    throw "Le dossier '$Path' n'existe pas."
}

$root = (Get-Item -LiteralPath $Path).FullName
$files = Get-ChildItem -LiteralPath $root -File -Force -Recurse:$Recurse

if (-not $files) {
    Write-Host "Aucun fichier trouve dans '$root'." -ForegroundColor Yellow
    exit
}

$ok = 0; $unknown = 0
foreach ($f in $files) {
    $year = Get-YearFromName -Name $f.BaseName

    if ($year) {
        $targetDir = Join-Path $root $year
        if ($WhatIf) {
            if (-not (Test-Path -LiteralPath $targetDir)) {
                Write-Host "[WhatIf] Creer dossier: $targetDir"
            }
            Write-Host "[WhatIf] Deplacer '$($f.Name)' -> '$targetDir\'"
        }
        else {
            Ensure-Dir $targetDir
            $dest = Join-Path $targetDir $f.Name

            # Évite d'écraser : si existe, suffixe (1), (2), ...
            if (Test-Path -LiteralPath $dest) {
                $base = [IO.Path]::GetFileNameWithoutExtension($f.Name)
                $ext = [IO.Path]::GetExtension($f.Name)
                $i = 1
                do {
                    $candidate = Join-Path $targetDir ("{0} ({1}){2}" -f $base, $i, $ext)
                    $i++
                } while (Test-Path -LiteralPath $candidate)
                $dest = $candidate
            }
            Move-Item -LiteralPath $f.FullName -Destination $dest
        }
        $ok++
    }
    else {
        $unknown++
        if ($UnknownFolder -and -not [string]::IsNullOrWhiteSpace($UnknownFolder)) {
            $unknownDir = Join-Path $root $UnknownFolder
            if ($WhatIf) {
                if (-not (Test-Path -LiteralPath $unknownDir)) {
                    Write-Host "[WhatIf] Creer dossier: $unknownDir"
                }
                Write-Host "[WhatIf] Deplacer (sans date) '$($f.Name)' -> '$unknownDir\'"
            }
            else {
                Ensure-Dir $unknownDir
                $dest = Join-Path $unknownDir $f.Name
                if (Test-Path -LiteralPath $dest) {
                    $base = [IO.Path]::GetFileNameWithoutExtension($f.Name)
                    $ext = [IO.Path]::GetExtension($f.Name)
                    $i = 1
                    do {
                        $candidate = Join-Path $unknownDir ("{0} ({1}){2}" -f $base, $i, $ext)
                        $i++
                    } while (Test-Path -LiteralPath $candidate)
                    $dest = $candidate
                }
                Move-Item -LiteralPath $f.FullName -Destination $dest
            }
        }
        else {
            Write-Host "Nom non reconnu, laisse en place : $($f.Name)" -ForegroundColor DarkYellow
        }
    }
}

Write-Host ""
Write-Host "Termine. Ranges: $ok  |  Sans date detectee: $unknown" -ForegroundColor Green
