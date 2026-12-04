param(
    [string]$Sdk = 'C:\Android\sdk',
    [string]$BuildTools = '35.0.0',
    [string]$Platform = 'android-35',
    [int]$VersionCode = 1,
    [string]$VersionName = '0.1.0',
    [string]$Web = (Join-Path $PSScriptRoot '..\web'),
    [string]$KeyStore = $env:ANDROID_KEYSTORE,
    [string]$KeyAlias = $env:ANDROID_KEY_ALIAS
)
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$bt = Join-Path $Sdk "build-tools\$BuildTools"
$androidJar = Join-Path $Sdk "platforms\$Platform\android.jar"
$out = Join-Path $here 'build'
if (-not $env:JAVA_HOME) {
    $env:JAVA_HOME = (& java -XshowSettings:properties -version 2>&1 | Select-String 'java.home' | ForEach-Object { ($_ -split '=', 2)[1].Trim() })
}
$jbin = Join-Path $env:JAVA_HOME 'bin'

function Run($exe) {
    $ErrorActionPreference = 'Continue'
    & $exe @args
    if ($LASTEXITCODE -ne 0) { throw "$exe failed ($LASTEXITCODE)" }
}

Remove-Item -Recurse -Force $out -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force "$out\gen", "$out\classes", "$out\dex", "$out\assets" | Out-Null
if (-not (Test-Path (Join-Path $Web 'index.html'))) { throw "画面がありません: $Web\index.html" }
Copy-Item (Join-Path $Web '*.html') "$out\assets"

Run "$bt\aapt2.exe" compile --dir "$here\res" -o "$out\res.zip"
Run "$bt\aapt2.exe" link -I $androidJar --manifest "$here\AndroidManifest.xml" -o "$out\unsigned.apk" -A "$out\assets" `
    --java "$out\gen" --min-sdk-version 26 --target-sdk-version 35 `
    --version-code $VersionCode --version-name $VersionName "$out\res.zip"

$srcs = @(Get-ChildItem -Recurse "$here\src", "$out\gen" -Filter *.java | ForEach-Object { $_.FullName })
Run "$jbin\javac.exe" --release 11 -encoding UTF-8 -nowarn -classpath $androidJar -d "$out\classes" @srcs
$classes = @(Get-ChildItem -Recurse "$out\classes" -Filter *.class | ForEach-Object { $_.FullName })
Run "$bt\d8.bat" --release --min-api 26 --lib $androidJar --output "$out\dex" @classes

Push-Location "$out\dex"
try { Run "$jbin\jar.exe" --update --no-manifest --file "$out\unsigned.apk" classes.dex } finally { Pop-Location }
Run "$bt\zipalign.exe" -f -p 4 "$out\unsigned.apk" "$out\aligned.apk"

if (-not $KeyStore -or -not (Test-Path $KeyStore)) { throw "署名鍵がありません: -KeyStore を指定（または ANDROID_KEYSTORE）" }
if (-not $env:ANDROID_KEY_PASS) { throw "ANDROID_KEY_PASS が未設定" }
$pw = $env:ANDROID_KEY_PASS
$apk = Join-Path $out "HanasuBoard-$VersionName.apk"
Run "$bt\apksigner.bat" sign --ks $KeyStore --ks-pass "pass:$pw" --ks-key-alias $KeyAlias --out $apk "$out\aligned.apk"
Run "$bt\apksigner.bat" verify $apk
Remove-Item "$out\unsigned.apk", "$out\aligned.apk", "$out\res.zip" -ErrorAction SilentlyContinue
Write-Host "できました: $apk"
