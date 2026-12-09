param(
    [string]$Flutter = 'D:\tools\flutter\bin\flutter.bat',
    [string]$AndroidSdk = 'D:\Android\Sdk',
    [string]$JavaHome = 'C:\Program Files\Android\Android Studio\jbr'
)

# Ne transmet au compilateur que l'URL et la clé publique Supabase.
# Aucune clé service_role, Gemini ou GeniusPay n'entre dans l'application.
$ErrorActionPreference = 'Stop'
$racine = Split-Path $PSScriptRoot -Parent
$config = @{}
Get-Content (Join-Path $racine '.env.local') | ForEach-Object {
    if ($_ -match '^([A-Za-z_][A-Za-z0-9_]*)=(.*)$') {
        $config[$matches[1]] = $matches[2].Trim().Trim('"').Trim("'")
    }
}
if (-not $config['SUPABASE_URL'] -or -not $config['SUPABASE_ANON_KEY']) {
    throw 'Renseigner SUPABASE_URL et SUPABASE_ANON_KEY dans .env.local.'
}
if (-not (Test-Path $Flutter)) { throw 'SDK Flutter introuvable.' }

$sdkFlutter = Split-Path (Split-Path $Flutter -Parent) -Parent
$env:JAVA_HOME = $JavaHome
$env:ANDROID_HOME = $AndroidSdk
$env:ANDROID_SDK_ROOT = $AndroidSdk
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'
# Exception Git limitée au SDK utilisé par ce processus, jamais globale.
$env:GIT_CONFIG_COUNT = '1'
$env:GIT_CONFIG_KEY_0 = 'safe.directory'
$env:GIT_CONFIG_VALUE_0 = $sdkFlutter.Replace('\', '/')

function Invoke-FlutterCommand([string[]]$Arguments) {
    # Windows PowerShell 5 traite les avertissements Java sur stderr comme
    # des ErrorRecords. Seul le code de sortie indique l'échec du compilateur.
    $preference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $Flutter @Arguments
        $code = $LASTEXITCODE
        if ($code -ne 0) { throw "Flutter a retourné le code $code." }
    } finally {
        $ErrorActionPreference = $preference
    }
}

$local = Join-Path $racine 'app\android\local.properties'
$ancien = if (Test-Path $local) { Get-Content $local -Raw } else { $null }
try {
    "sdk.dir=$($AndroidSdk.Replace('\','/'))`nflutter.sdk=$($sdkFlutter.Replace('\','/'))" |
        Set-Content $local -Encoding ASCII
    Push-Location (Join-Path $racine 'app')
    Invoke-FlutterCommand @('pub', 'get')
    Invoke-FlutterCommand @('analyze')
    Invoke-FlutterCommand @('test')
    $argumentsBuild = @(
        'build', 'apk', '--release', '--no-pub',
        "--dart-define=APP_SUPABASE_URL=$($config['SUPABASE_URL'])",
        "--dart-define=APP_SUPABASE_ANON_KEY=$($config['SUPABASE_ANON_KEY'])"
    )
    if ($config['GOOGLE_CLIENT_ID'] -and $config['GOOGLE_CLIENT_SECRET']) {
        $argumentsBuild += '--dart-define=APP_GOOGLE_AUTH_ENABLED=true'
    }
    Invoke-FlutterCommand -Arguments $argumentsBuild
    $apk = Join-Path $racine 'app\build\app\outputs\flutter-apk\app-release.apk'
    $destination = Join-Path $racine 'dist'
    New-Item -ItemType Directory -Path $destination -Force | Out-Null
    $versionLigne = Get-Content (Join-Path $racine 'app\pubspec.yaml') |
        Where-Object { $_ -match '^version:\s*([^\s+]+)' } |
        Select-Object -First 1
    if ($versionLigne -notmatch '^version:\s*([^\s+]+)') {
        throw 'Version absente de app/pubspec.yaml.'
    }
    $versionLivrable = $matches[1]
    $livrable = Join-Path $destination "NutriSnap-$versionLivrable.apk"
    Copy-Item $apk $livrable -Force
    (Get-FileHash $livrable -Algorithm SHA256).Hash | Set-Content "$livrable.sha256"
    Write-Output "APK : $livrable"
} finally {
    Pop-Location
    if ($null -ne $ancien) { Set-Content $local -Value $ancien -NoNewline }
}
