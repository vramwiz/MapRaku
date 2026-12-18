# Delphi 37のSDKソースから、地図DLL専用のSkiaユニットを生成する。
# SDK本体は書き換えず、生成物はリポジトリへ追加しない。
param([string]$RadRoot = $env:BDS)
$ErrorActionPreference = 'Stop'
if (-not $RadRoot) { $RadRoot = Join-Path ${env:ProgramFiles(x86)} 'Embarcadero\Studio\37.0' }
$source = Join-Path $RadRoot 'source\rtl\common\System.Skia.pas'
$text = [IO.File]::ReadAllText($source) -replace '\r\n', [string][char]10
$nl = [string][char]10
function Replace-Once([string]$pattern, [string]$replacement) {
    $regex = [regex]$pattern
    if ($regex.Matches($script:text).Count -ne 1) { throw "Unsupported System.Skia.pas: $pattern" }
    $script:text = $regex.Replace($script:text, $replacement, 1)
}
# Delphiのクラス初期化もDLLのローダーロック内で走る。API接続と
# ネイティブ側へのコールバック登録を公開初期化関数から実行する形にする。
Replace-Once '(?s)class constructor TSkObject\.Create;\nbegin\n  SkInitialize;\nend;' 'class constructor TSkObject.Create; begin end;'
Replace-Once '(?s)class destructor TSkObject\.Destroy;\nbegin\n  SkFinalize;\nend;' 'class destructor TSkObject.Destroy; begin end;'
$types = @('TGrPersistentCacheBaseClass','TGrShaderErrorHandlerBaseClass',
    'TSkTraceMemoryDumpBaseClass','TSkParticleEffect',
    'TSkResourceProviderBaseClass','TSkStreamAdapter','TSkWStreamAdapter')
$entry = 'procedure InitializeMapRakuSkiaBindings;'
foreach ($type in $types) {
    $q = [regex]::Escape($type)
    Replace-Once ("(?ms)(^  $q\s*=\s*class\b(?:(?!^  end;).)*?)\bclass constructor Create;") ('$1public' + $nl + '    class procedure RegisterNativeCallbacks; static;' + $nl + '  strict private')
    Replace-Once ("(?m)^class constructor $q\.Create;") "class procedure $type.RegisterNativeCallbacks;"
}
$body = $entry + $nl + 'begin' + $nl +
    (($types | ForEach-Object { '  ' + $_ + '.RegisterNativeCallbacks;' }) -join $nl) + $nl + 'end;' + $nl + $nl
Replace-Once '(?m)^implementation$' ($entry + $nl + $nl + 'implementation')
Replace-Once '(?m)^initialization$' ($body + 'initialization')
$target = Join-Path $PSScriptRoot '..\Lib\TextRenderer\Generated\System.Skia.pas'
$target = [IO.Path]::GetFullPath($target)
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
if (-not [IO.File]::Exists($target) -or [IO.File]::ReadAllText($target) -cne $text) {
    [IO.File]::WriteAllText($target, $text, [Text.UTF8Encoding]::new($true))
}
