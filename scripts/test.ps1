<#
.SYNOPSIS
    Runs the DoomPB verification suite on Windows.

.DESCRIPTION
    Performs a real PureBasic syntax check, a real build, the synthetic WAD
    header/directory, lump lookup/payload, PLAYPAL/patch, framebuffer/
    presentation, COLORMAP/PNAMES, TEXTURE1/TEXTURE2 definition, composite
    wall-texture, flat/sprite namespace, vanilla map binary, map loader/
    validation and M2 end-to-end resource/map integration unit tests, the M3-01
    fixed-point suite with its optional IWAD harness, the M3-02 BAM angle/exact
    trig-table/geometry suite with synthetic and optional IWAD integration, the
    M3-03 deterministic BSP traversal unit suite B01-B48, its synthetic
    WAD/level/camera/trace I01-I03 integration and optional real-IWAD I04, the
    M3-04 screen-projection/wall-clipping/occlusion unit suite WC01-WC52, its
    synthetic WAD/level/camera/online-visibility I01-I03 integration and optional
    real-IWAD catalog-aware I04, M3-05 vertical wall projection/tier rendering
    unit suite WP01-WP56, its synthetic WAD/level/camera/frame integration
    WI01-WI03 and optional real-IWAD wall-render WI04, M3-06 textured wall-column/
    vanilla-lighting unit suite WT01-WT60, its synthetic texture/COLORMAP
    integration TI01-TI03 and optional real-IWAD textured TI04, M3-07 synthetic
    release integration MR01-MR36 and RI01-RI03, optional real-IWAD release RI04,
    BEN01 wall-only frame timing, M4-01 visplane/real-flat unit suite PL01-PL60,
    its synthetic combined wall+flat integration PI01-PI03 and optional real-IWAD
    combined walls+flats PI04, the M4-02 sky mapping/frame/cache unit suite
    SK01-SK48, its synthetic sky integration SI01-SI03 and optional real-IWAD
    SI04, M4-07 release unit/integration suites, optional MRR owner replay and
    interior camera sweep, and smoke tests against the produced executable: --version, --help,
    no-argument startup, unknown-option handling, --lump-info argument validation
    and nonblocking --show-title/--show-planes/--show-sky failures. No commercial
    game data and no display are needed for the synthetic suite. When -IwadPath
    supplies an owner-owned legal IWAD, optional M3-03 I04, M3-04 I04, M3-05 WI04,
    M3-06 TI04, M3-07 RI04, M4-01 PI04, M4-02 SI04 and --map-info CLI checks
    additionally run read-only on the same file.

    Exit code 0 means every check passed; 1 means at least one check failed.

.PARAMETER CompilerPath
    Explicit path (or command name) of pbcompiler, forwarded to build.ps1.

.PARAMETER IwadPath
    Optional owner-provided legal IWAD path. It is never printed into committed
    files or logs. Without it, optional M3-03 I04, M3-04 I04, M3-05 WI04,
    M3-06 TI04, M3-07 RI04, M4-01 PI04 and M4-02 SI04 are reported NOT RUN and
    no commercial game data is read.

.EXAMPLE
    ./scripts/test.ps1
#>
[CmdletBinding()]
param(
    [string]$CompilerPath = '',
    [string]$IwadPath = ''
)

$ErrorActionPreference = 'Stop'

$scriptDir   = $PSScriptRoot
$repoRoot    = Split-Path -Parent $scriptDir
$buildScript = Join-Path $scriptDir 'build.ps1'
$exePath     = Join-Path $repoRoot 'build\DoomPB.exe'
$unitTestExe = Join-Path $repoRoot 'build\DoomPB-WadTests.exe'
$lumpTestExe = Join-Path $repoRoot 'build\DoomPB-WadLumpTests.exe'
$graphicsTestExe = Join-Path $repoRoot 'build\DoomPB-WadGraphicsTests.exe'
$displayTestExe = Join-Path $repoRoot 'build\DoomPB-WadDisplayTests.exe'
$resourceTestExe = Join-Path $repoRoot 'build\DoomPB-WadResourceTests.exe'
$textureDefTestExe = Join-Path $repoRoot 'build\DoomPB-WadTextureDefsTests.exe'
$compositeTestExe = Join-Path $repoRoot 'build\DoomPB-WadCompositeTests.exe'
$flatSpriteTestExe = Join-Path $repoRoot 'build\DoomPB-WadFlatSpriteTests.exe'
$mapTypesTestExe = Join-Path $repoRoot 'build\DoomPB-WadMapTypesTests.exe'
$mapLoaderTestExe = Join-Path $repoRoot 'build\DoomPB-WadMapLoaderTests.exe'
$integrationTestExe = Join-Path $repoRoot 'build\DoomPB-M2IntegrationTests.exe'
$fixedTestExe = Join-Path $repoRoot 'build\DoomPB-FixedMathTests.exe'
$fixedIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3FixedIwadTests.exe'
$geometryTestExe = Join-Path $repoRoot 'build\DoomPB-AngleGeometryTests.exe'
$geometryIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M3GeometryTests.exe'
$geometryIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3GeometryIwadTests.exe'
$bspTestExe = Join-Path $repoRoot 'build\DoomPB-BspTraversalTests.exe'
$bspIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M3BspTests.exe'
$bspIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3BspIwadTests.exe'
$wallClippingTestExe = Join-Path $repoRoot 'build\DoomPB-WallClippingTests.exe'
$wallClippingIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallClipTests.exe'
$wallClippingIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallClipIwadTests.exe'
$wallProjectionTestExe = Join-Path $repoRoot 'build\DoomPB-WallProjectionTests.exe'
$wallRenderIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallRenderTests.exe'
$wallRenderIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallRenderIwadTests.exe'
$wallTextureTestExe = Join-Path $repoRoot 'build\DoomPB-WallTextureTests.exe'
$wallTextureIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallTextureTests.exe'
$wallTextureIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3WallTextureIwadTests.exe'
$m3ReleaseTestExe = Join-Path $repoRoot 'build\DoomPB-M3ReleaseTests.exe'
$m3ReleaseIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M3ReleaseIwadTests.exe'
$m3ReleaseBenchmarkExe = Join-Path $repoRoot 'build\DoomPB-M3ReleaseBenchmark.exe'
$planeTestExe = Join-Path $repoRoot 'build\DoomPB-PlaneRenderTests.exe'
$planeIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M4PlaneTests.exe'
$planeIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M4PlaneIwadTests.exe'
$releaseTestExe = Join-Path $repoRoot 'build\DoomPB-M4ReleaseTests.exe'
$releaseIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M4ReleaseIntegrationTests.exe'
$releaseIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M4ReleaseIwadTests.exe'
$cameraSweepIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M4CameraSweepIwadTests.exe'
$releaseBenchmarkExe = Join-Path $repoRoot 'build\DoomPB-M4ReleaseBenchmark.exe'
$ticTestExe = Join-Path $repoRoot 'build\DoomPB-TicSchedulerTests.exe'
$ticIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M5TicIntegrationTests.exe'
$ticIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M5TicIwadTests.exe'

$script:checks   = 0
$script:failures = 0

function Test-Condition {
    param(
        [bool]$Condition,
        [string]$Description
    )
    $script:checks++
    if ($Condition) {
        Write-Host "PASS: $Description" -ForegroundColor Green
    } else {
        Write-Host "FAIL: $Description" -ForegroundColor Red
        $script:failures++
    }
}

function Invoke-BuildStep {
    param([switch]$Check, [switch]$Test, [switch]$LumpTest, [switch]$GraphicsTest, [switch]$DisplayTest, [switch]$ResourceTest, [switch]$TextureDefTest, [switch]$CompositeTest, [switch]$FlatSpriteTest, [switch]$MapTypesTest, [switch]$MapLoaderTest, [switch]$IntegrationTest, [switch]$FixedTest, [switch]$FixedIwadTest, [switch]$GeometryTest, [switch]$GeometryIntegrationTest, [switch]$GeometryIwadTest, [switch]$BspTest, [switch]$BspIntegrationTest, [switch]$BspIwadTest, [switch]$WallClippingTest, [switch]$WallClippingIntegrationTest, [switch]$WallClippingIwadTest, [switch]$WallProjectionTest, [switch]$WallRenderIntegrationTest, [switch]$WallRenderIwadTest, [switch]$WallTextureTest, [switch]$WallTextureIntegrationTest, [switch]$WallTextureIwadTest, [switch]$PlaneTest, [switch]$PlaneIntegrationTest, [switch]$PlaneIwadTest, [switch]$SkyTest, [switch]$SkyIntegrationTest, [switch]$SkyIwadTest, [switch]$MaskedTest, [switch]$MaskedIntegrationTest, [switch]$MaskedIwadTest, [switch]$RendererCorrectnessTest, [switch]$RendererCorrectnessIntegrationTest, [switch]$RendererReplayIwadTest, [switch]$RendererSweepIwadTest, [switch]$SpriteRenderTest, [switch]$SpriteIntegrationTest, [switch]$SpriteIwadTest, [switch]$SpriteSweepIwadTest, [switch]$PSpriteTest, [switch]$PSpriteIntegrationTest, [switch]$PSpriteIwadTest, [switch]$PSpriteSweepIwadTest, [switch]$AnimationTest, [switch]$AnimationIntegrationTest, [switch]$AnimationIwadTest, [switch]$AnimationSweepIwadTest, [switch]$M3ReleaseTest, [switch]$M3ReleaseIwadTest, [switch]$M3ReleaseBenchmark, [switch]$ReleaseTest, [switch]$ReleaseIntegrationTest, [switch]$ReleaseIwadTest, [switch]$CameraSweepIwadTest, [switch]$ReleaseBenchmark, [switch]$TicTest, [switch]$TicIntegrationTest, [switch]$TicIwadTest)
    if ([string]::IsNullOrWhiteSpace($CompilerPath)) {
        & $buildScript -Check:$Check -Test:$Test -LumpTest:$LumpTest -GraphicsTest:$GraphicsTest -DisplayTest:$DisplayTest -ResourceTest:$ResourceTest -TextureDefTest:$TextureDefTest -CompositeTest:$CompositeTest -FlatSpriteTest:$FlatSpriteTest -MapTypesTest:$MapTypesTest -MapLoaderTest:$MapLoaderTest -IntegrationTest:$IntegrationTest -FixedTest:$FixedTest -FixedIwadTest:$FixedIwadTest -GeometryTest:$GeometryTest -GeometryIntegrationTest:$GeometryIntegrationTest -GeometryIwadTest:$GeometryIwadTest -BspTest:$BspTest -BspIntegrationTest:$BspIntegrationTest -BspIwadTest:$BspIwadTest -WallClippingTest:$WallClippingTest -WallClippingIntegrationTest:$WallClippingIntegrationTest -WallClippingIwadTest:$WallClippingIwadTest -WallProjectionTest:$WallProjectionTest -WallRenderIntegrationTest:$WallRenderIntegrationTest -WallRenderIwadTest:$WallRenderIwadTest -WallTextureTest:$WallTextureTest -WallTextureIntegrationTest:$WallTextureIntegrationTest -WallTextureIwadTest:$WallTextureIwadTest -M3ReleaseTest:$M3ReleaseTest -M3ReleaseIwadTest:$M3ReleaseIwadTest -M3ReleaseBenchmark:$M3ReleaseBenchmark -PlaneTest:$PlaneTest -PlaneIntegrationTest:$PlaneIntegrationTest -PlaneIwadTest:$PlaneIwadTest -SkyTest:$SkyTest -SkyIntegrationTest:$SkyIntegrationTest -SkyIwadTest:$SkyIwadTest -MaskedTest:$MaskedTest -MaskedIntegrationTest:$MaskedIntegrationTest -MaskedIwadTest:$MaskedIwadTest -RendererCorrectnessTest:$RendererCorrectnessTest -RendererCorrectnessIntegrationTest:$RendererCorrectnessIntegrationTest -RendererReplayIwadTest:$RendererReplayIwadTest -RendererSweepIwadTest:$RendererSweepIwadTest -SpriteRenderTest:$SpriteRenderTest -SpriteIntegrationTest:$SpriteIntegrationTest -SpriteIwadTest:$SpriteIwadTest -SpriteSweepIwadTest:$SpriteSweepIwadTest -PSpriteTest:$PSpriteTest -PSpriteIntegrationTest:$PSpriteIntegrationTest -PSpriteIwadTest:$PSpriteIwadTest -PSpriteSweepIwadTest:$PSpriteSweepIwadTest -AnimationTest:$AnimationTest -AnimationIntegrationTest:$AnimationIntegrationTest -AnimationIwadTest:$AnimationIwadTest -AnimationSweepIwadTest:$AnimationSweepIwadTest -ReleaseTest:$ReleaseTest -ReleaseIntegrationTest:$ReleaseIntegrationTest -ReleaseIwadTest:$ReleaseIwadTest -CameraSweepIwadTest:$CameraSweepIwadTest -ReleaseBenchmark:$ReleaseBenchmark -TicTest:$TicTest -TicIntegrationTest:$TicIntegrationTest -TicIwadTest:$TicIwadTest
    } else {
        & $buildScript -Check:$Check -Test:$Test -LumpTest:$LumpTest -GraphicsTest:$GraphicsTest -DisplayTest:$DisplayTest -ResourceTest:$ResourceTest -TextureDefTest:$TextureDefTest -CompositeTest:$CompositeTest -FlatSpriteTest:$FlatSpriteTest -MapTypesTest:$MapTypesTest -MapLoaderTest:$MapLoaderTest -IntegrationTest:$IntegrationTest -FixedTest:$FixedTest -FixedIwadTest:$FixedIwadTest -GeometryTest:$GeometryTest -GeometryIntegrationTest:$GeometryIntegrationTest -GeometryIwadTest:$GeometryIwadTest -BspTest:$BspTest -BspIntegrationTest:$BspIntegrationTest -BspIwadTest:$BspIwadTest -WallClippingTest:$WallClippingTest -WallClippingIntegrationTest:$WallClippingIntegrationTest -WallClippingIwadTest:$WallClippingIwadTest -WallProjectionTest:$WallProjectionTest -WallRenderIntegrationTest:$WallRenderIntegrationTest -WallRenderIwadTest:$WallRenderIwadTest -WallTextureTest:$WallTextureTest -WallTextureIntegrationTest:$WallTextureIntegrationTest -WallTextureIwadTest:$WallTextureIwadTest -M3ReleaseTest:$M3ReleaseTest -M3ReleaseIwadTest:$M3ReleaseIwadTest -M3ReleaseBenchmark:$M3ReleaseBenchmark -PlaneTest:$PlaneTest -PlaneIntegrationTest:$PlaneIntegrationTest -PlaneIwadTest:$PlaneIwadTest -SkyTest:$SkyTest -SkyIntegrationTest:$SkyIntegrationTest -SkyIwadTest:$SkyIwadTest -MaskedTest:$MaskedTest -MaskedIntegrationTest:$MaskedIntegrationTest -MaskedIwadTest:$MaskedIwadTest -RendererCorrectnessTest:$RendererCorrectnessTest -RendererCorrectnessIntegrationTest:$RendererCorrectnessIntegrationTest -RendererReplayIwadTest:$RendererReplayIwadTest -RendererSweepIwadTest:$RendererSweepIwadTest -SpriteRenderTest:$SpriteRenderTest -SpriteIntegrationTest:$SpriteIntegrationTest -SpriteIwadTest:$SpriteIwadTest -SpriteSweepIwadTest:$SpriteSweepIwadTest -PSpriteTest:$PSpriteTest -PSpriteIntegrationTest:$PSpriteIntegrationTest -PSpriteIwadTest:$PSpriteIwadTest -PSpriteSweepIwadTest:$PSpriteSweepIwadTest -AnimationTest:$AnimationTest -AnimationIntegrationTest:$AnimationIntegrationTest -AnimationIwadTest:$AnimationIwadTest -AnimationSweepIwadTest:$AnimationSweepIwadTest -ReleaseTest:$ReleaseTest -ReleaseIntegrationTest:$ReleaseIntegrationTest -ReleaseIwadTest:$ReleaseIwadTest -CameraSweepIwadTest:$CameraSweepIwadTest -ReleaseBenchmark:$ReleaseBenchmark -TicTest:$TicTest -TicIntegrationTest:$TicIntegrationTest -TicIwadTest:$TicIwadTest -CompilerPath $CompilerPath
    }
    return $LASTEXITCODE
}

function Invoke-DoomPB {
    param([string[]]$Arguments)
    $output = & $exePath @Arguments 2>&1 | Out-String
    return [pscustomobject]@{
        ExitCode = $LASTEXITCODE
        Output   = $output
    }
}

function Invoke-DoomPBTimeout {
    param(
        [string[]]$Arguments,
        [int]$TimeoutMs = 10000
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exePath
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $quoted = @()
    foreach ($a in $Arguments) {
        if ($a -match '[\s"]') {
            $quoted += '"' + ($a -replace '"', '\"') + '"'
        } else {
            $quoted += $a
        }
    }
    $psi.Arguments = ($quoted -join ' ')
    $p = [System.Diagnostics.Process]::Start($psi)
    $outTask = $p.StandardOutput.ReadToEndAsync()
    $errTask = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($TimeoutMs)) {
        try { $p.Kill() } catch {}
        return [pscustomobject]@{
            ExitCode = -999
            TimedOut = $true
            Output   = "TIMEOUT after $TimeoutMs ms"
        }
    }
    $p.WaitForExit()
    return [pscustomobject]@{
        ExitCode = $p.ExitCode
        TimedOut = $false
        Output   = ($outTask.Result + $errTask.Result)
    }
}

function Get-TicSummaryTokens {
    param([string]$Output)
    $tokens = @{}
    foreach ($line in ($Output -split "`r?`n")) {
        if ($line -match '^Summary:\s*(.*)$') {
            $body = $Matches[1]
            foreach ($pair in ($body -split '\s+')) {
                if ($pair -match '^([^=]+)=(.*)$') {
                    $tokens[$Matches[1]] = $Matches[2]
                }
            }
            break
        }
    }
    return $tokens
}

Write-Host '== Syntax check =='
$status = Invoke-BuildStep -Check
Test-Condition ($status -eq 0) "PureBasic syntax check exits with 0 (got $status)"
if ($status -ne 0) {
    Write-Host "Aborting: syntax check failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== Build =='
$status = Invoke-BuildStep
Test-Condition ($status -eq 0) "PureBasic build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $exePath -PathType Leaf) "build output exists: $exePath"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $exePath -PathType Leaf)) {
    Write-Host "Aborting: build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD unit test build =='
$status = Invoke-BuildStep -Check -Test
Test-Condition ($status -eq 0) "WAD test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -Test
Test-Condition ($status -eq 0) "WAD test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $unitTestExe -PathType Leaf) "WAD test output exists: $unitTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $unitTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD lump lookup/payload test build =='
$status = Invoke-BuildStep -Check -LumpTest
Test-Condition ($status -eq 0) "WAD lump test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -LumpTest
Test-Condition ($status -eq 0) "WAD lump test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $lumpTestExe -PathType Leaf) "WAD lump test output exists: $lumpTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $lumpTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD lump test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD header/directory unit tests =='
& $unitTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD graphics decoder test build =='
$status = Invoke-BuildStep -Check -GraphicsTest
Test-Condition ($status -eq 0) "WAD graphics test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -GraphicsTest
Test-Condition ($status -eq 0) "WAD graphics test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $graphicsTestExe -PathType Leaf) "WAD graphics test output exists: $graphicsTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $graphicsTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD graphics test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD lump lookup/payload unit tests =='
& $lumpTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD lump tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD framebuffer/presentation test build =='
$status = Invoke-BuildStep -Check -DisplayTest
Test-Condition ($status -eq 0) "WAD display test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -DisplayTest
Test-Condition ($status -eq 0) "WAD display test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $displayTestExe -PathType Leaf) "WAD display test output exists: $displayTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $displayTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD display test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD PLAYPAL/patch decoder unit tests =='
& $graphicsTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD graphics tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD framebuffer/presentation unit tests =='
& $displayTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD display tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD COLORMAP/PNAMES test build =='
$status = Invoke-BuildStep -Check -ResourceTest
Test-Condition ($status -eq 0) "WAD resource test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -ResourceTest
Test-Condition ($status -eq 0) "WAD resource test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $resourceTestExe -PathType Leaf) "WAD resource test output exists: $resourceTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $resourceTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD resource test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD COLORMAP/PNAMES unit tests =='
& $resourceTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD resource tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD TEXTURE1/TEXTURE2 test build =='
$status = Invoke-BuildStep -Check -TextureDefTest
Test-Condition ($status -eq 0) "WAD texture definition test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -TextureDefTest
Test-Condition ($status -eq 0) "WAD texture definition test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $textureDefTestExe -PathType Leaf) "WAD texture definition test output exists: $textureDefTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $textureDefTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD texture definition test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD TEXTURE1/TEXTURE2 unit tests =='
& $textureDefTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD texture definition tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD composite texture test build =='
$status = Invoke-BuildStep -Check -CompositeTest
Test-Condition ($status -eq 0) "WAD composite test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -CompositeTest
Test-Condition ($status -eq 0) "WAD composite test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $compositeTestExe -PathType Leaf) "WAD composite test output exists: $compositeTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $compositeTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD composite test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD composite texture unit tests =='
& $compositeTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD composite tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD flat/sprite namespace test build =='
$status = Invoke-BuildStep -Check -FlatSpriteTest
Test-Condition ($status -eq 0) "WAD flat/sprite test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -FlatSpriteTest
Test-Condition ($status -eq 0) "WAD flat/sprite test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $flatSpriteTestExe -PathType Leaf) "WAD flat/sprite test output exists: $flatSpriteTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $flatSpriteTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD flat/sprite test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD flat/sprite unit tests =='
& $flatSpriteTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD flat/sprite tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD map binary test build =='
$status = Invoke-BuildStep -Check -MapTypesTest
Test-Condition ($status -eq 0) "WAD map types test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -MapTypesTest
Test-Condition ($status -eq 0) "WAD map types test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $mapTypesTestExe -PathType Leaf) "WAD map types test output exists: $mapTypesTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $mapTypesTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD map types test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD map binary unit tests =='
& $mapTypesTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD map binary tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== WAD map loader/validation test build =='
$status = Invoke-BuildStep -Check -MapLoaderTest
Test-Condition ($status -eq 0) "WAD map loader test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -MapLoaderTest
Test-Condition ($status -eq 0) "WAD map loader test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $mapLoaderTestExe -PathType Leaf) "WAD map loader test output exists: $mapLoaderTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $mapLoaderTestExe -PathType Leaf)) {
    Write-Host "Aborting: WAD map loader test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== WAD map loader/validation unit tests =='
& $mapLoaderTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic WAD map loader tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== M3-01 fixed-point math test build =='
$status = Invoke-BuildStep -Check -FixedTest
Test-Condition ($status -eq 0) "M3 fixed-point test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -FixedTest
Test-Condition ($status -eq 0) "M3 fixed-point test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $fixedTestExe -PathType Leaf) "M3 fixed-point test output exists: $fixedTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $fixedTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3 fixed-point test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-01 fixed-point math unit tests =='
& $fixedTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3 fixed-point tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== M3-01 optional IWAD fixed-point test build =='
$status = Invoke-BuildStep -Check -FixedIwadTest
Test-Condition ($status -eq 0) "M3 optional IWAD fixed-point test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -FixedIwadTest
Test-Condition ($status -eq 0) "M3 optional IWAD fixed-point test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $fixedIwadTestExe -PathType Leaf) "M3 optional IWAD fixed-point test output exists: $fixedIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $fixedIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3 optional IWAD fixed-point test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-01 optional IWAD fixed-point tests (no local path) =='
$fixedIwadOutput = & $fixedIwadTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "optional IWAD fixed-point tests exit with 0 without a WAD path (got $status)"
Test-Condition ($fixedIwadOutput -match 'NOT RUN') "optional IWAD fixed-point tests report NOT RUN without a path"

Write-Host ''
Write-Host '== M3-02 angle/geometry unit test build =='
$status = Invoke-BuildStep -Check -GeometryTest
Test-Condition ($status -eq 0) "M3-02 angle/geometry test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -GeometryTest
Test-Condition ($status -eq 0) "M3-02 angle/geometry test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $geometryTestExe -PathType Leaf) "M3-02 angle/geometry test output exists: $geometryTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $geometryTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-02 angle/geometry test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-02 angle/geometry unit tests =='
& $geometryTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-02 angle/geometry tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== M3-02 synthetic geometry integration test build =='
$status = Invoke-BuildStep -Check -GeometryIntegrationTest
Test-Condition ($status -eq 0) "M3-02 synthetic geometry integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -GeometryIntegrationTest
Test-Condition ($status -eq 0) "M3-02 synthetic geometry integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $geometryIntegrationTestExe -PathType Leaf) "M3-02 synthetic geometry integration test output exists: $geometryIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $geometryIntegrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-02 synthetic geometry integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-02 synthetic geometry integration tests =='
& $geometryIntegrationTestExe
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-02 geometry integration tests exit with 0 (got $status)"

Write-Host ''
Write-Host '== M3-02 optional IWAD angle/geometry test build =='
$status = Invoke-BuildStep -Check -GeometryIwadTest
Test-Condition ($status -eq 0) "M3-02 optional IWAD geometry test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -GeometryIwadTest
Test-Condition ($status -eq 0) "M3-02 optional IWAD geometry test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $geometryIwadTestExe -PathType Leaf) "M3-02 optional IWAD geometry test output exists: $geometryIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $geometryIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-02 optional IWAD geometry test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-02 optional IWAD angle/geometry tests (no local path) =='
$geometryIwadOutput = & $geometryIwadTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "optional IWAD geometry tests exit with 0 without a WAD path (got $status)"
Test-Condition ($geometryIwadOutput -match 'NOT RUN') "optional IWAD geometry tests report NOT RUN without a path"

Write-Host ''
Write-Host '== M3-03 BSP traversal unit test build =='
$status = Invoke-BuildStep -Check -BspTest
Test-Condition ($status -eq 0) "M3-03 BSP unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -BspTest
Test-Condition ($status -eq 0) "M3-03 BSP unit test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $bspTestExe -PathType Leaf) "M3-03 BSP unit test output exists: $bspTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $bspTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-03 BSP unit test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-03 BSP traversal unit tests (B01-B48) =='
$bspUnitOutput = & $bspTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-03 BSP traversal tests exit with 0 (got $status)"
Test-Condition ($bspUnitOutput -match 'Cases: 48, assertions: 669, failures: 0') "M3-03 B01-B48 runs 48 cases/669 assertions/0 failures"

Write-Host ''
Write-Host '== M3-03 BSP synthetic integration test build =='
$status = Invoke-BuildStep -Check -BspIntegrationTest
Test-Condition ($status -eq 0) "M3-03 BSP integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -BspIntegrationTest
Test-Condition ($status -eq 0) "M3-03 BSP integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $bspIntegrationTestExe -PathType Leaf) "M3-03 BSP integration test output exists: $bspIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $bspIntegrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-03 BSP integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-03 BSP synthetic integration tests (I01-I03) =='
$bspIntegrationOutput = & $bspIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-03 BSP integration tests exit with 0 (got $status)"
Test-Condition ($bspIntegrationOutput -match 'Cases: 3, assertions: 87, failures: 0') "M3-03 I01-I03 runs 3 cases/87 assertions/0 failures"

Write-Host ''
Write-Host '== M3-03 optional IWAD BSP integration test build =='
$status = Invoke-BuildStep -Check -BspIwadTest
Test-Condition ($status -eq 0) "M3-03 optional IWAD BSP test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -BspIwadTest
Test-Condition ($status -eq 0) "M3-03 optional IWAD BSP test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $bspIwadTestExe -PathType Leaf) "M3-03 optional IWAD BSP test output exists: $bspIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $bspIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-03 optional IWAD BSP test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-03 optional IWAD BSP integration tests =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $bspIwadOutput = & $bspIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional IWAD BSP tests exit with 0 without a WAD path (got $status)"
    Test-Condition ($bspIwadOutput -match 'NOT RUN') "optional IWAD BSP tests report NOT RUN without a path"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $bspIwadOutput = & $bspIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional IWAD BSP E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($bspIwadOutput -match '(?m)^RESULT: PASS') "optional IWAD BSP integration reports PASS"
        Test-Condition ($bspIwadOutput -match 'E1M1: player-start camera') "optional IWAD BSP integration actually ran E1M1"
        Test-Condition ($bspIwadOutput -match 'E4M1: player-start camera') "optional IWAD BSP integration actually ran E4M1"
        Test-Condition ($bspIwadOutput -match 'owner IWAD remains unchanged') "owner IWAD read-only size/MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M3-04 wall-clipping unit test build =='
$status = Invoke-BuildStep -Check -WallClippingTest
Test-Condition ($status -eq 0) "M3-04 wall-clipping unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallClippingTest
Test-Condition ($status -eq 0) "M3-04 wall-clipping unit test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallClippingTestExe -PathType Leaf) "M3-04 wall-clipping unit test output exists: $wallClippingTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallClippingTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-04 wall-clipping unit test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-04 wall-clipping unit tests (WC01-WC52) =='
$wallClippingUnitOutput = & $wallClippingTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-04 wall-clipping unit tests exit with 0 (got $status)"
Test-Condition ($wallClippingUnitOutput -match 'Cases: 52, assertions: 474, failures: 0') "M3-04 WC01-WC52 runs 52 cases/474 assertions/0 failures"

Write-Host ''
Write-Host '== M3-04 synthetic wall-clipping integration test build =='
$status = Invoke-BuildStep -Check -WallClippingIntegrationTest
Test-Condition ($status -eq 0) "M3-04 wall-clipping integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallClippingIntegrationTest
Test-Condition ($status -eq 0) "M3-04 wall-clipping integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallClippingIntegrationTestExe -PathType Leaf) "M3-04 synthetic wall-clipping integration test output exists: $wallClippingIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallClippingIntegrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-04 synthetic wall-clipping integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-04 synthetic wall-clipping integration tests (I01-I03) =='
$wallClippingIntegrationOutput = & $wallClippingIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-04 wall-clipping integration tests exit with 0 (got $status)"
Test-Condition ($wallClippingIntegrationOutput -match 'Cases: 3, assertions: 115, failures: 0') "M3-04 I01-I03 runs 3 cases/115 assertions/0 failures"

Write-Host ''
Write-Host '== M3-04 optional IWAD wall-clipping test build =='
$status = Invoke-BuildStep -Check -WallClippingIwadTest
Test-Condition ($status -eq 0) "M3-04 optional IWAD wall-clipping test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallClippingIwadTest
Test-Condition ($status -eq 0) "M3-04 optional IWAD wall-clipping test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallClippingIwadTestExe -PathType Leaf) "M3-04 optional IWAD wall-clipping test output exists: $wallClippingIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallClippingIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-04 optional IWAD wall-clipping test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-04 optional IWAD wall-clipping tests =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $wallClippingIwadOutput = & $wallClippingIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional IWAD wall-clipping tests exit with 0 without a WAD path (got $status)"
    Test-Condition ($wallClippingIwadOutput -match 'NOT RUN') "optional IWAD wall-clipping tests report NOT RUN without a path"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $wallClippingIwadOutput = & $wallClippingIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional IWAD wall-clipping E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($wallClippingIwadOutput -match '(?m)^RESULT: PASS') "optional IWAD wall-clipping integration reports PASS"
        Test-Condition ($wallClippingIwadOutput -match 'E1M1: cull-free 238 nodes') "optional IWAD wall-clipping integration actually measured E1M1"
        Test-Condition ($wallClippingIwadOutput -match 'E1M2: cull-free 447 nodes') "optional IWAD wall-clipping integration actually measured E1M2"
        Test-Condition ($wallClippingIwadOutput -match 'E4M1: cull-free 195 nodes') "optional IWAD wall-clipping integration actually measured E4M1"
        Test-Condition ($wallClippingIwadOutput -match 'match decoded seg/line/side/sector identity') "optional IWAD spans were source-identity audited"
        Test-Condition ($wallClippingIwadOutput -match 'owner IWAD remains unchanged') "owner IWAD read-only size/MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M2 end-to-end integration test build =='
$status = Invoke-BuildStep -Check -IntegrationTest
Test-Condition ($status -eq 0) "M2 integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -IntegrationTest
Test-Condition ($status -eq 0) "M2 integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $integrationTestExe -PathType Leaf) "M2 integration test output exists: $integrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $integrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M2 integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M2 end-to-end integration tests =='
if (-not [string]::IsNullOrWhiteSpace($IwadPath) -and
    (Test-Path -LiteralPath $IwadPath -PathType Leaf)) {
    & $integrationTestExe $IwadPath
} else {
    & $integrationTestExe
}
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "M2 integration tests (synthetic or owner-I04 mode) exit with 0 (got $status)"

Write-Host ''
Write-Host '== M3-05 wall projection unit test build =='
$status = Invoke-BuildStep -Check -WallProjectionTest
Test-Condition ($status -eq 0) "M3-05 wall projection unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallProjectionTest
Test-Condition ($status -eq 0) "M3-05 wall projection unit test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallProjectionTestExe -PathType Leaf) "M3-05 wall projection unit test output exists: $wallProjectionTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallProjectionTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-05 wall projection unit test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-05 wall projection unit tests (WP01-WP56) =='
$wallProjectionUnitOutput = & $wallProjectionTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-05 wall projection unit tests exit with 0 (got $status)"
Test-Condition ($wallProjectionUnitOutput -match 'Cases: 56, assertions: 738, failures: 0') "M3-05 WP01-WP56 runs 56 cases/738 assertions/0 failures"

Write-Host ''
Write-Host '== M3-05 synthetic wall-render integration test build =='
$status = Invoke-BuildStep -Check -WallRenderIntegrationTest
Test-Condition ($status -eq 0) "M3-05 synthetic wall-render integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallRenderIntegrationTest
Test-Condition ($status -eq 0) "M3-05 synthetic wall-render integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallRenderIntegrationTestExe -PathType Leaf) "M3-05 synthetic wall-render test output exists: $wallRenderIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallRenderIntegrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-05 synthetic wall-render integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-05 synthetic wall-render integration tests (WI01-WI03) =='
$wallRenderIntegrationOutput = & $wallRenderIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-05 wall-render integration tests exit with 0 (got $status)"
Test-Condition ($wallRenderIntegrationOutput -match 'Cases: 3, assertions: 147, failures: 0') "M3-05 WI01-WI03 runs 3 cases/147 assertions/0 failures"

Write-Host ''
Write-Host '== M3-05 optional IWAD wall-render test build =='
$status = Invoke-BuildStep -Check -WallRenderIwadTest -WallTextureTest:$WallTextureTest -WallTextureIntegrationTest:$WallTextureIntegrationTest -WallTextureIwadTest:$WallTextureIwadTest
Test-Condition ($status -eq 0) "M3-05 optional IWAD wall-render test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallRenderIwadTest -WallTextureTest:$WallTextureTest -WallTextureIntegrationTest:$WallTextureIntegrationTest -WallTextureIwadTest:$WallTextureIwadTest
Test-Condition ($status -eq 0) "M3-05 optional IWAD wall-render test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallRenderIwadTestExe -PathType Leaf) "M3-05 optional IWAD wall-render test output exists: $wallRenderIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallRenderIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-05 optional IWAD wall-render test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-05 optional IWAD wall-render tests =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $wallRenderIwadOutput = & $wallRenderIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional IWAD wall-render tests exit with 0 without a WAD path (got $status)"
    Test-Condition ($wallRenderIwadOutput -match 'NOT RUN') "optional IWAD wall-render tests report NOT RUN without a path"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $wallRenderIwadOutput = & $wallRenderIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional IWAD wall-render E1M1/E1M2/E4M1 frame integration exits with 0 (got $status)"
        Test-Condition ($wallRenderIwadOutput -match '(?m)^RESULT: PASS') "optional IWAD wall-render integration reports PASS"
        Test-Condition ($wallRenderIwadOutput -match 'Cases: 1, assertions: 288, failures: 0') "optional IWAD wall-render WI04 runs 1 case/288 assertions/0 failures"
        Test-Condition ($wallRenderIwadOutput -match 'E1M1: frame spans 35') "optional IWAD wall-render actually rendered E1M1"
        Test-Condition ($wallRenderIwadOutput -match 'E1M2: frame spans 54') "optional IWAD wall-render actually rendered E1M2"
        Test-Condition ($wallRenderIwadOutput -match 'E4M1: frame spans 69') "optional IWAD wall-render actually rendered E4M1"
        Test-Condition ($wallRenderIwadOutput -match 'frame FNV-1a64 4A923E4D357C7BD1') "optional IWAD E1M1 locked frame hash reproduced"
        Test-Condition ($wallRenderIwadOutput -match 'frame FNV-1a64 0C9627E5C2FD8D35') "optional IWAD E1M2 locked frame hash reproduced"
        Test-Condition ($wallRenderIwadOutput -match 'frame FNV-1a64 9AEB8BDD16834359') "optional IWAD E4M1 locked frame hash reproduced"
        Test-Condition ($wallRenderIwadOutput -match 'FNV-1a64 spans 74B485154CE29B0B, counters 7ADB45DBF2611B77') "optional IWAD E1M1 M3-04 span/counters preserved"
        Test-Condition ($wallRenderIwadOutput -match 'FNV-1a64 spans 8AC0627513C4B619, counters 83CAB0E1049B850A') "optional IWAD E1M2 M3-04 span/counters preserved"
        Test-Condition ($wallRenderIwadOutput -match 'FNV-1a64 spans 9FD0B15A0F33197E, counters CCAA2442EB270717') "optional IWAD E4M1 M3-04 span/counters preserved"
        Test-Condition ($wallRenderIwadOutput -match 'owner IWAD remains unchanged') "owner IWAD read-only size/MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M3-06 textured wall unit test build =='
$status = Invoke-BuildStep -Check -WallTextureTest
Test-Condition ($status -eq 0) "M3-06 textured wall unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallTextureTest
Test-Condition ($status -eq 0) "M3-06 textured wall unit test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallTextureTestExe -PathType Leaf) "M3-06 textured wall unit test output exists: $wallTextureTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallTextureTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-06 textured wall unit test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-06 textured wall unit tests (WT01-WT60) =='
$wallTextureUnitOutput = & $wallTextureTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-06 textured wall unit tests exit with 0 (got $status)"
Test-Condition ($wallTextureUnitOutput -match '(?m)^RESULT: PASS') "M3-06 WT01-WT60 reports PASS"
Test-Condition ($wallTextureUnitOutput -match '\[WT60\]') "M3-06 unit suite actually executed WT60"

Write-Host ''
Write-Host '== M3-06 synthetic textured integration test build =='
$status = Invoke-BuildStep -Check -WallTextureIntegrationTest
Test-Condition ($status -eq 0) "M3-06 synthetic textured integration test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallTextureIntegrationTest
Test-Condition ($status -eq 0) "M3-06 synthetic textured integration test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallTextureIntegrationTestExe -PathType Leaf) "M3-06 synthetic textured integration output exists: $wallTextureIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallTextureIntegrationTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-06 synthetic textured integration test build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-06 synthetic textured integration tests (TI01-TI03) =='
$wallTextureIntegrationOutput = & $wallTextureIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-06 textured integration tests exit with 0 (got $status)"
Test-Condition ($wallTextureIntegrationOutput -match '(?m)^RESULT: PASS') "M3-06 TI01-TI03 reports PASS"
Test-Condition ($wallTextureIntegrationOutput -match '\[TI03\]') "M3-06 synthetic integration actually executed TI03"

Write-Host ''
Write-Host '== M3-06 optional IWAD textured integration test build =='
$status = Invoke-BuildStep -Check -WallTextureIwadTest
Test-Condition ($status -eq 0) "M3-06 optional IWAD textured integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -WallTextureIwadTest
Test-Condition ($status -eq 0) "M3-06 optional IWAD textured integration build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $wallTextureIwadTestExe -PathType Leaf) "M3-06 optional IWAD textured integration output exists: $wallTextureIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $wallTextureIwadTestExe -PathType Leaf)) {
    Write-Host "Aborting: M3-06 optional IWAD textured integration build failed." -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-06 optional IWAD textured integration tests (TI04) =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $wallTextureIwadOutput = & $wallTextureIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional M3-06 IWAD textured tests exit with 0 without a path (got $status)"
    Test-Condition ($wallTextureIwadOutput -match 'NOT RUN') "optional M3-06 IWAD textured tests report NOT RUN without a path"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists for M3-06"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $wallTextureIwadOutput = & $wallTextureIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional M3-06 IWAD textured E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($wallTextureIwadOutput -match '(?m)^RESULT: PASS') "optional M3-06 IWAD textured integration reports PASS"
        Test-Condition ($wallTextureIwadOutput -match 'E1M1.*transactional textured frame') "optional M3-06 actually rendered E1M1 textured frame"
        Test-Condition ($wallTextureIwadOutput -match 'E1M2.*transactional textured frame') "optional M3-06 actually rendered E1M2 textured frame"
        Test-Condition ($wallTextureIwadOutput -match 'E4M1.*transactional textured frame') "optional M3-06 actually rendered E4M1 textured frame"
        Test-Condition ($wallTextureIwadOutput -match 'frozen M3-05 debug frame hash 4A923E4D357C7BD1 preserved') "optional M3-06 E1M1 M3-05 debug hash preserved"
        Test-Condition ($wallTextureIwadOutput -match 'frozen M3-05 debug frame hash 0C9627E5C2FD8D35 preserved') "optional M3-06 E1M2 M3-05 debug hash preserved"
        Test-Condition ($wallTextureIwadOutput -match 'frozen M3-05 debug frame hash 9AEB8BDD16834359 preserved') "optional M3-06 E4M1 M3-05 debug hash preserved"
        Test-Condition ($wallTextureIwadOutput -match 'frozen M3-04 span fingerprint 74B485154CE29B0B preserved') "optional M3-06 E1M1 M3-04 span hash preserved"
        Test-Condition ($wallTextureIwadOutput -match 'frozen M3-04 counter fingerprint 7ADB45DBF2611B77 preserved') "optional M3-06 E1M1 M3-04 counter hash preserved"
        Test-Condition ($wallTextureIwadOutput -match 'repeat full 64,000-byte textured frame byte-for-byte identical') "optional M3-06 textured frames repeat byte-for-byte"
        Test-Condition ($wallTextureIwadOutput -match 'owner IWAD remains unchanged') "optional M3-06 owner IWAD read-only size/MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M3-07 synthetic release integration test build =='
$status = Invoke-BuildStep -Check -M3ReleaseTest
Test-Condition ($status -eq 0) "M3-07 synthetic release test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -M3ReleaseTest
Test-Condition ($status -eq 0) "M3-07 synthetic release test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $m3ReleaseTestExe -PathType Leaf) "M3-07 synthetic release test output exists: $m3ReleaseTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $m3ReleaseTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M3-07 synthetic release test build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-07 synthetic release integration tests (MR01-MR36, RI01-RI03) =='
$m3ReleaseOutput = & $m3ReleaseTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M3-07 release integration tests exit with 0 (got $status)"
Test-Condition ($m3ReleaseOutput -match '(?m)^RESULT: PASS') "M3-07 synthetic release integration reports PASS"
Test-Condition ($m3ReleaseOutput -match 'Cases: 39, assertions: 444, failures: 0') "M3-07 runs 39 cases/444 assertions/0 failures"
Test-Condition ($m3ReleaseOutput -match '\[MR36\]') "M3-07 synthetic suite actually executed MR36"
Test-Condition ($m3ReleaseOutput -match '\[RI01\]') "M3-07 synthetic suite actually executed RI01"
Test-Condition ($m3ReleaseOutput -match '\[RI03\]') "M3-07 synthetic suite actually executed RI03"

Write-Host ''
Write-Host '== M3-07 optional IWAD release integration test build =='
$status = Invoke-BuildStep -Check -M3ReleaseIwadTest
Test-Condition ($status -eq 0) "M3-07 optional IWAD release test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -M3ReleaseIwadTest
Test-Condition ($status -eq 0) "M3-07 optional IWAD release test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $m3ReleaseIwadTestExe -PathType Leaf) "M3-07 optional IWAD release test output exists: $m3ReleaseIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $m3ReleaseIwadTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M3-07 optional IWAD release test build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-07 optional IWAD release integration tests (RI04) =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $m3ReleaseIwadOutput = & $m3ReleaseIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional M3-07 RI04 tests exit with 0 without a path (got $status)"
    Test-Condition ($m3ReleaseIwadOutput -match 'NOT RUN') "optional M3-07 RI04 tests report NOT RUN without a path"
    Test-Condition ($m3ReleaseIwadOutput -match 'Cases: 0, assertions: 0, failures: 0') "optional M3-07 RI04 no-argument mode is clean"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists for M3-07"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $m3ReleaseIwadOutput = & $m3ReleaseIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional M3-07 RI04 E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($m3ReleaseIwadOutput -match '(?m)^RESULT: PASS') "optional M3-07 RI04 reports PASS"
        Test-Condition ($m3ReleaseIwadOutput -match 'Cases: 1, assertions: 149, failures: 0') "M3-07 RI04 runs 1 case/149 assertions/0 failures"
        Test-Condition ($m3ReleaseIwadOutput -match 'known Ultimate Doom 1.9ud local identity 12408292 bytes/MD5 observed') "M3-07 RI04 observed the known owner IWAD identity"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M1.*transactional textured frame') "optional M3-07 actually rendered E1M1 textured frame"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M2.*transactional textured frame') "optional M3-07 actually rendered E1M2 textured frame"
        Test-Condition ($m3ReleaseIwadOutput -match 'E4M1.*transactional textured frame') "optional M3-07 actually rendered E4M1 textured frame"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M1 observed textured hash \(NOT LOCKED\): 183BA53FCECECBC8') "M3-07 E1M1 observed textured hash remains 183BA53FCECECBC8"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M2 observed textured hash \(NOT LOCKED\): 835A0339A38B190E') "M3-07 E1M2 observed textured hash remains 835A0339A38B190E"
        Test-Condition ($m3ReleaseIwadOutput -match 'E4M1 observed textured hash \(NOT LOCKED\): 03B5C8CFA517FC7E') "M3-07 E4M1 observed textured hash remains 03B5C8CFA517FC7E"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M1 independent raw-PATCH composition equals production for 6 bounded textures \(0 pixel/mask/mask-width mismatch\)') "M3-07 E1M1 independent raw composition sampled six textures with zero mismatch"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M2 independent raw-PATCH composition equals production for 6 bounded textures \(0 pixel/mask/mask-width mismatch\)') "M3-07 E1M2 independent raw composition sampled six textures with zero mismatch"
        Test-Condition ($m3ReleaseIwadOutput -match 'E4M1 independent raw-PATCH composition equals production for 4 bounded textures \(0 pixel/mask/mask-width mismatch\)') "M3-07 E4M1 independent raw composition sampled four textures with zero mismatch"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M1 independent raw COLORMAP mismatches: tables 0, texels 0') "M3-07 E1M1 raw COLORMAP is exhaustively identical"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M2 independent raw COLORMAP mismatches: tables 0, texels 0') "M3-07 E1M2 raw COLORMAP is exhaustively identical"
        Test-Condition ($m3ReleaseIwadOutput -match 'E4M1 independent raw COLORMAP mismatches: tables 0, texels 0') "M3-07 E4M1 raw COLORMAP is exhaustively identical"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M1 frame-pixel independent sample NOT RUN: no safe first-span one-sided middle \(reason 3\)') "M3-07 E1M1 bounded frame-pixel oracle honestly NOT RUN with reason 3"
        Test-Condition ($m3ReleaseIwadOutput -match 'E1M2 independent first-span middle pixel samples matched 1, mismatches 0') "M3-07 E1M2 bounded first-span pixel equals target"
        Test-Condition ($m3ReleaseIwadOutput -match 'E4M1 independent first-span middle pixel samples matched 1, mismatches 0') "M3-07 E4M1 bounded first-span pixel equals target"
        Test-Condition ($m3ReleaseIwadOutput -match 'residual reference gap: whole clipped-span chronology') "M3-07 RI04 reports the residual full-C-frame comparison gap"
        Test-Condition ($m3ReleaseIwadOutput -match 'owner IWAD remains unchanged') "optional M3-07 owner IWAD read-only size/MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M3-07 wall-only frame benchmark build =='
$status = Invoke-BuildStep -Check -M3ReleaseBenchmark
Test-Condition ($status -eq 0) "M3-07 frame benchmark syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -M3ReleaseBenchmark
Test-Condition ($status -eq 0) "M3-07 frame benchmark build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $m3ReleaseBenchmarkExe -PathType Leaf) "M3-07 frame benchmark output exists: $m3ReleaseBenchmarkExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $m3ReleaseBenchmarkExe -PathType Leaf)) {
    Write-Host 'Aborting: M3-07 frame benchmark build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M3-07 wall-only frame benchmark (BEN01) =='
$m3ReleaseBenchmarkOutput = & $m3ReleaseBenchmarkExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "M3-07 BEN01 frame benchmark exits with 0 (got $status)"
Test-Condition ($m3ReleaseBenchmarkOutput -match '(?m)^RESULT: PASS') "M3-07 BEN01 reports PASS"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'Cases: 1, assertions: 67, failures: 0') "M3-07 BEN01 runs 1 case/67 assertions/0 failures"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'clock frequency 10000000 ticks/s, resolution 1 us') "M3-07 BEN01 uses verified Windows QPC 10 MHz/1 us clock"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'cold end-to-end wall preview: cycles 2 warmup \+ 11 measured') "M3-07 BEN01 recorded the cold end-to-end cycle counts"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'warm textured frame-only: cycles 20 warmup \+ 100 measured') "M3-07 BEN01 recorded the warm textured cycle counts"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'warm debug-colour frame-only: cycles 10 warmup \+ 100 measured') "M3-07 BEN01 recorded the warm debug cycle counts"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'allocations: warm total 13 observed fixture budget 13; compose 3 unique') "M3-07 BEN01 observed fixed pre-column allocation/composition counters"
Test-Condition ($m3ReleaseBenchmarkOutput -match 'No WADReadLump/AllocateMemory/TextureCompose appears in the per-column') "M3-07 BEN01 reports the static per-column draw-path audit"

Write-Host ''
Write-Host '== M4-01 visplane/real-flat unit test build =='
$status = Invoke-BuildStep -Check -PlaneTest
Test-Condition ($status -eq 0) "M4-01 plane unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -PlaneTest
Test-Condition ($status -eq 0) "M4-01 plane unit test build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $planeTestExe -PathType Leaf) "M4-01 plane unit test output exists: $planeTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $planeTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-01 plane unit test build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-01 visplane/real-flat unit tests (PL01-PL60) =='
$planeUnitOutput = & $planeTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-01 plane unit tests exit with 0 (got $status)"
Test-Condition ($planeUnitOutput -match '(?m)^RESULT: PASS') "M4-01 PL01-PL60 reports PASS"
Test-Condition ($planeUnitOutput -match 'Cases: 60, assertions: 214, failures: 0') "M4-01 unit suite runs 60 cases/214 assertions/0 failures"
Test-Condition ($planeUnitOutput -match '\[PL01\]|CASE PL01:') "M4-01 unit suite actually executed PL01"
Test-Condition ($planeUnitOutput -match '\[PL60\]|CASE PL60:') "M4-01 unit suite actually executed PL60"

Write-Host ''
Write-Host '== M4-01 synthetic combined wall+flat integration build =='
$status = Invoke-BuildStep -Check -PlaneIntegrationTest
Test-Condition ($status -eq 0) "M4-01 synthetic plane integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -PlaneIntegrationTest
Test-Condition ($status -eq 0) "M4-01 synthetic plane integration build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $planeIntegrationTestExe -PathType Leaf) "M4-01 synthetic plane integration output exists: $planeIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $planeIntegrationTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-01 synthetic plane integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-01 synthetic combined wall+flat integration tests (PI01-PI03) =='
$planeIntegrationOutput = & $planeIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-01 plane integration tests exit with 0 (got $status)"
Test-Condition ($planeIntegrationOutput -match '(?m)^RESULT: PASS') "M4-01 PI01-PI03 reports PASS"
Test-Condition ($planeIntegrationOutput -match 'Cases: 3, assertions: 76, failures: 0') "M4-01 synthetic integration runs 3 cases/76 assertions/0 failures"
Test-Condition ($planeIntegrationOutput -match 'CASE PI01:') "M4-01 synthetic integration actually executed PI01"
Test-Condition ($planeIntegrationOutput -match 'CASE PI02:') "M4-01 synthetic integration actually executed PI02"
Test-Condition ($planeIntegrationOutput -match 'CASE PI03:') "M4-01 synthetic integration actually executed PI03"

Write-Host ''
Write-Host '== M4-01 optional IWAD combined walls+flats integration build =='
$status = Invoke-BuildStep -Check -PlaneIwadTest
Test-Condition ($status -eq 0) "M4-01 optional IWAD plane integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -PlaneIwadTest
Test-Condition ($status -eq 0) "M4-01 optional IWAD plane integration build exits with 0 (got $status)"
Test-Condition (Test-Path -LiteralPath $planeIwadTestExe -PathType Leaf) "M4-01 optional IWAD plane integration output exists: $planeIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $planeIwadTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-01 optional IWAD plane integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-01 optional IWAD combined walls+flats tests (PI04) =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $planeIwadOutput = & $planeIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional M4-01 PI04 tests exit with 0 without a path (got $status)"
    Test-Condition ($planeIwadOutput -match 'NOT RUN') "optional M4-01 PI04 tests report NOT RUN without a path"
    Test-Condition ($planeIwadOutput -match 'Cases: 0, assertions: 0, failures: 0') "optional M4-01 PI04 no-argument mode is clean"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists for M4-01"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $planeIwadOutput = & $planeIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional M4-01 PI04 E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($planeIwadOutput -match '(?m)^RESULT: PASS') "optional M4-01 PI04 reports PASS"
        Test-Condition ($planeIwadOutput -match 'Cases: 1, assertions: 150, failures: 0') "M4-01 PI04 runs 1 case/150 assertions/0 failures"
        Test-Condition ($planeIwadOutput -match 'matches known Ultimate Doom 1\.9ud identification 1') "M4-01 PI04 observed the known owner IWAD identity"
        Test-Condition ($planeIwadOutput -match 'E1M1 new combined wall\+flat frame #1 succeeds') "optional M4-01 actually rendered E1M1 combined frame"
        Test-Condition ($planeIwadOutput -match 'E1M2 new combined wall\+flat frame #1 succeeds') "optional M4-01 actually rendered E1M2 combined frame"
        Test-Condition ($planeIwadOutput -match 'E4M1 new combined wall\+flat frame #1 succeeds') "optional M4-01 actually rendered E4M1 combined frame"
        Test-Condition ($planeIwadOutput -match 'E1M1 frozen M3-04 span fingerprint 74B485154CE29B0B preserved') "optional M4-01 E1M1 M3-04 span hash preserved"
        Test-Condition ($planeIwadOutput -match 'E1M2 frozen M3-04 span fingerprint 8AC0627513C4B619 preserved') "optional M4-01 E1M2 M3-04 span hash preserved"
        Test-Condition ($planeIwadOutput -match 'E4M1 frozen M3-04 span fingerprint 9FD0B15A0F33197E preserved') "optional M4-01 E4M1 M3-04 span hash preserved"
        Test-Condition ($planeIwadOutput -match 'E1M1 frozen M3-05 debug frame hash 4A923E4D357C7BD1 preserved') "optional M4-01 E1M1 M3-05 debug hash preserved"
        Test-Condition ($planeIwadOutput -match 'E1M2 frozen M3-05 debug frame hash 0C9627E5C2FD8D35 preserved') "optional M4-01 E1M2 M3-05 debug hash preserved"
        Test-Condition ($planeIwadOutput -match 'E4M1 frozen M3-05 debug frame hash 9AEB8BDD16834359 preserved') "optional M4-01 E4M1 M3-05 debug hash preserved"
        Test-Condition ($planeIwadOutput -match 'E1M1 real FlatLoad 64x64 floor/ceiling pixels present') "optional M4-01 E1M1 real flats visible"
        Test-Condition ($planeIwadOutput -match 'E1M2 real FlatLoad 64x64 floor/ceiling pixels present') "optional M4-01 E1M2 real flats visible"
        Test-Condition ($planeIwadOutput -match 'E1M1 explicit 0/1 coverage marks resolve exactly') "optional M4-01 E1M1 coverage audit exact"
        Test-Condition ($planeIwadOutput -match 'repeat combined full 64,000-byte frame identical') "optional M4-01 combined frames repeat byte-for-byte"
        Test-Condition ($planeIwadOutput -match 'owner IWAD MD5 fingerprint unchanged after read-only pass') "optional M4-01 owner IWAD read-only MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M4-02 sky unit test build =='
$status = Invoke-BuildStep -Check -SkyTest
Test-Condition ($status -eq 0) "M4-02 sky unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -SkyTest
Test-Condition ($status -eq 0) "M4-02 sky unit test build exits with 0 (got $status)"
$skyUnitTestExe = Join-Path $repoRoot 'build\DoomPB-M4SkyUnitTests.exe'
Test-Condition (Test-Path -LiteralPath $skyUnitTestExe -PathType Leaf) "M4-02 sky unit test output exists: $skyUnitTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $skyUnitTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-02 sky unit test build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-02 sky mapping/frame/cache unit tests (SK01-SK48) =='
$skyUnitOutput = & $skyUnitTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-02 sky unit tests exit with 0 (got $status)"
Test-Condition ($skyUnitOutput -match '(?m)^RESULT: PASS') "M4-02 SK01-SK48 reports PASS"
Test-Condition ($skyUnitOutput -match 'Cases: 48, assertions: 349, failures: 0') "M4-02 unit suite runs 48 cases/349 assertions/0 failures"
Test-Condition ($skyUnitOutput -match 'CASE SK01:') "M4-02 unit suite actually executed SK01"
Test-Condition ($skyUnitOutput -match 'CASE SK48:') "M4-02 unit suite actually executed SK48"

Write-Host ''
Write-Host '== M4-02 synthetic sky integration build =='
$status = Invoke-BuildStep -Check -SkyIntegrationTest
Test-Condition ($status -eq 0) "M4-02 synthetic sky integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -SkyIntegrationTest
Test-Condition ($status -eq 0) "M4-02 synthetic sky integration build exits with 0 (got $status)"
$skyIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M4SkyTests.exe'
Test-Condition (Test-Path -LiteralPath $skyIntegrationTestExe -PathType Leaf) "M4-02 synthetic sky integration output exists: $skyIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $skyIntegrationTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-02 synthetic sky integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-02 synthetic sky integration tests (SI01-SI03) =='
$skyIntegrationOutput = & $skyIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-02 sky integration tests exit with 0 (got $status)"
Test-Condition ($skyIntegrationOutput -match '(?m)^RESULT: PASS') "M4-02 SI01-SI03 reports PASS"
Test-Condition ($skyIntegrationOutput -match 'Cases: 3, assertions: 140, failures: 0') "M4-02 synthetic integration runs 3 cases/140 assertions/0 failures"
Test-Condition ($skyIntegrationOutput -match 'CASE SI01:') "M4-02 synthetic integration actually executed SI01"
Test-Condition ($skyIntegrationOutput -match 'CASE SI02:') "M4-02 synthetic integration actually executed SI02"
Test-Condition ($skyIntegrationOutput -match 'CASE SI03:') "M4-02 synthetic integration actually executed SI03"

Write-Host ''
Write-Host '== M4-02 optional IWAD sky integration build =='
$status = Invoke-BuildStep -Check -SkyIwadTest
Test-Condition ($status -eq 0) "M4-02 optional IWAD sky integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -SkyIwadTest
Test-Condition ($status -eq 0) "M4-02 optional IWAD sky integration build exits with 0 (got $status)"
$skyIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M4SkyIwadTests.exe'
Test-Condition (Test-Path -LiteralPath $skyIwadTestExe -PathType Leaf) "M4-02 optional IWAD sky integration output exists: $skyIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $skyIwadTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-02 optional IWAD sky integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-02 optional IWAD sky integration tests (SI04) =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $skyIwadOutput = & $skyIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional M4-02 SI04 tests exit with 0 without a path (got $status)"
    Test-Condition ($skyIwadOutput -match 'NOT RUN') "optional M4-02 SI04 tests report NOT RUN without a path"
    Test-Condition ($skyIwadOutput -match 'Cases: 0, assertions: 0, failures: 0') "optional M4-02 SI04 no-argument mode is clean"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists for M4-02"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $skyIwadOutput = & $skyIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional M4-02 SI04 E1M1/E1M2/E4M1 integration exits with 0 (got $status)"
        Test-Condition ($skyIwadOutput -match '(?m)^RESULT: PASS') "optional M4-02 SI04 reports PASS"
        Test-Condition ($skyIwadOutput -match 'Cases: 1, assertions: 85, failures: 0') "M4-02 SI04 runs 1 case/85 assertions/0 failures"
        Test-Condition ($skyIwadOutput -match 'known Ultimate Doom 1\.9ud 1') "M4-02 SI04 observed the known owner IWAD identity"
        Test-Condition ($skyIwadOutput -match 'E1M1 no-sky frame byte-identical to legacy') "optional M4-02 E1M1 no-sky frame identical"
        Test-Condition ($skyIwadOutput -match 'E1M2 no-sky frame byte-identical to legacy') "optional M4-02 E1M2 no-sky frame identical"
        Test-Condition ($skyIwadOutput -match 'E4M1 layer coverage sums to 64,000') "optional M4-02 E4M1 sky layer audit exact"
        Test-Condition ($skyIwadOutput -match 'E4M1 independent raw patch/COLORMAP sky texel samples match') "optional M4-02 E4M1 raw sky texel samples match"
        Test-Condition ($skyIwadOutput -match 'owner IWAD MD5 unchanged') "optional M4-02 owner IWAD read-only MD5 unchanged"
    }
}

Write-Host ''
Write-Host '== M4-03 masked midtexture/drawseg unit test build =='
$status = Invoke-BuildStep -Check -MaskedTest
Test-Condition ($status -eq 0) "M4-03 masked unit test syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -MaskedTest
Test-Condition ($status -eq 0) "M4-03 masked unit test build exits with 0 (got $status)"
$maskedUnitTestExe = Join-Path $repoRoot 'build\DoomPB-M4MaskedUnitTests.exe'
Test-Condition (Test-Path -LiteralPath $maskedUnitTestExe -PathType Leaf) "M4-03 masked unit test output exists: $maskedUnitTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $maskedUnitTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-03 masked unit test build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-03 masked midtexture/drawseg unit tests (DM01-DM64) =='
$maskedUnitOutput = & $maskedUnitTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-03 masked unit tests exit with 0 (got $status)"
Test-Condition ($maskedUnitOutput -match '(?m)^RESULT: PASS') "M4-03 DM01-DM64 reports PASS"
Test-Condition ($maskedUnitOutput -match 'Cases: 64, assertions: 199, failures: 0') "M4-03 unit suite runs 64 cases/199 assertions/0 failures"
Test-Condition ($maskedUnitOutput -match 'CASE DM01:') "M4-03 unit suite actually executed DM01"
Test-Condition ($maskedUnitOutput -match 'CASE DM64:') "M4-03 unit suite actually executed DM64"

Write-Host ''
Write-Host '== M4-03 synthetic masked overlay integration build =='
$status = Invoke-BuildStep -Check -MaskedIntegrationTest
Test-Condition ($status -eq 0) "M4-03 synthetic masked integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -MaskedIntegrationTest
Test-Condition ($status -eq 0) "M4-03 synthetic masked integration build exits with 0 (got $status)"
$maskedIntegrationTestExe = Join-Path $repoRoot 'build\DoomPB-M4MaskedTests.exe'
Test-Condition (Test-Path -LiteralPath $maskedIntegrationTestExe -PathType Leaf) "M4-03 synthetic masked integration output exists: $maskedIntegrationTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $maskedIntegrationTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-03 synthetic masked integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-03 synthetic masked overlay integration tests (DI01-DI03) =='
$maskedIntegrationOutput = & $maskedIntegrationTestExe 2>&1 | Out-String
$status = $LASTEXITCODE
Test-Condition ($status -eq 0) "synthetic M4-03 masked integration tests exit with 0 (got $status)"
Test-Condition ($maskedIntegrationOutput -match '(?m)^RESULT: PASS') "M4-03 DI01-DI03 reports PASS"
Test-Condition ($maskedIntegrationOutput -match 'Cases: 3, assertions: 104, failures: 0') "M4-03 synthetic integration runs 3 cases/104 assertions/0 failures"
Test-Condition ($maskedIntegrationOutput -match 'CASE DI01:') "M4-03 synthetic integration actually executed DI01"
Test-Condition ($maskedIntegrationOutput -match 'CASE DI02:') "M4-03 synthetic integration actually executed DI02"
Test-Condition ($maskedIntegrationOutput -match 'CASE DI03:') "M4-03 synthetic integration actually executed DI03"

Write-Host ''
Write-Host '== M4-03 optional IWAD masked overlay integration build =='
$status = Invoke-BuildStep -Check -MaskedIwadTest
Test-Condition ($status -eq 0) "M4-03 optional IWAD masked integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -MaskedIwadTest
Test-Condition ($status -eq 0) "M4-03 optional IWAD masked integration build exits with 0 (got $status)"
$maskedIwadTestExe = Join-Path $repoRoot 'build\DoomPB-M4MaskedIwadTests.exe'
Test-Condition (Test-Path -LiteralPath $maskedIwadTestExe -PathType Leaf) "M4-03 optional IWAD masked integration output exists: $maskedIwadTestExe"
if ($status -ne 0 -or -not (Test-Path -LiteralPath $maskedIwadTestExe -PathType Leaf)) {
    Write-Host 'Aborting: M4-03 optional IWAD masked integration build failed.' -ForegroundColor Red
    exit 1
}

Write-Host ''
Write-Host '== M4-03 optional IWAD masked overlay integration tests (DI04) =='
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $maskedIwadOutput = & $maskedIwadTestExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "optional M4-03 DI04 tests exit with 0 without a path (got $status)"
    Test-Condition ($maskedIwadOutput -match 'NOT RUN') "optional M4-03 DI04 tests report NOT RUN without a path"
    Test-Condition ($maskedIwadOutput -match 'Cases: 0, assertions: 0, failures: 0') "optional M4-03 DI04 no-argument mode is clean"
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) "explicit owner IWAD path exists for M4-03"
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $maskedIwadOutput = & $maskedIwadTestExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "optional M4-03 DI04 E1M1/E1M2/E4M1/E1M6 integration exits with 0 (got $status)"
        Test-Condition ($maskedIwadOutput -match '(?m)^RESULT: PASS') "optional M4-03 DI04 reports PASS"
        Test-Condition ($maskedIwadOutput -match 'Cases: 1, assertions: 119, failures: 0') "M4-03 DI04 runs 1 case/119 assertions/0 failures"
        Test-Condition ($maskedIwadOutput -match 'known Ultimate Doom 1\.9ud 1') "M4-03 DI04 observed the known owner IWAD identity"
        Test-Condition ($maskedIwadOutput -match 'E1M1 masked overlay frame succeeds') "optional M4-03 actually rendered the E1M1 masked frame"
        Test-Condition ($maskedIwadOutput -match 'E1M2 masked overlay frame succeeds') "optional M4-03 actually rendered the E1M2 masked frame"
        Test-Condition ($maskedIwadOutput -match 'E4M1 masked overlay frame succeeds') "optional M4-03 actually rendered the E4M1 masked frame"
        Test-Condition ($maskedIwadOutput -match 'E1M6 bounded player-start/heading view writes real masked pixels') "optional M4-03 observed a real view with visible masked pixels"
        Test-Condition ($maskedIwadOutput -match 'E1M6 independent raw samples opaque/hole/clip [1-9][0-9]*/[1-9][0-9]*/[1-9][0-9]*; mismatches 0') "optional M4-03 independently replayed raw PATCH/COLORMAP samples match"
        Test-Condition ($maskedIwadOutput -match 'E1M6 probe records/columns \d+/\d+; direct/composite columns \d+/\d+') "optional M4-03 probe classifies every captured masked column"
        Test-Condition ($maskedIwadOutput -match 'out-of-post clamp \d+; clipped/clamped/offscreen \d+/\d+/\d+; cache direct/fallback columns \d+/\d+') "optional M4-03 reports out-of-post clamp and composite fallback counters"
        Test-Condition ($maskedIwadOutput -match 'no byte changed outside the overlay coverage mask') "optional M4-03 overlay audit preserved bytes outside the overlay"
        Test-Condition ($maskedIwadOutput -match 'owner IWAD MD5 unchanged') "optional M4-03 owner IWAD read-only MD5 unchanged"
    }
}

Write-Host ''
Write-Host ''
Write-Host '== M4-03a renderer correctness =='
$status = Invoke-BuildStep -Check -RendererCorrectnessTest
Test-Condition ($status -eq 0) "M4-03a renderer-correctness unit syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -RendererCorrectnessTest
Test-Condition ($status -eq 0) "M4-03a renderer-correctness unit build exits with 0 (got $status)"
$rendererCorrectnessUnitExe = Join-Path $repoRoot 'build\DoomPB-RendererCorrectnessTests.exe'
Test-Condition (Test-Path -LiteralPath $rendererCorrectnessUnitExe -PathType Leaf) "M4-03a renderer-correctness unit output exists"
if ($status -eq 0 -and (Test-Path -LiteralPath $rendererCorrectnessUnitExe -PathType Leaf)) {
    $rendererCorrectnessUnitOutput = & $rendererCorrectnessUnitExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "M4-03a RC01-RC18 unit tests exit with 0 (got $status)"
    Test-Condition ($rendererCorrectnessUnitOutput -match '(?m)^RESULT: PASS') "M4-03a RC01-RC18 reports PASS"
    Test-Condition ($rendererCorrectnessUnitOutput -match 'Cases: 18, assertions: 152, failures: 0') "M4-03a unit suite runs 18 cases/152 assertions/0 failures"
    Test-Condition ($rendererCorrectnessUnitOutput -match '\[RC01\]') "M4-03a unit suite actually executed RC01"
    Test-Condition ($rendererCorrectnessUnitOutput -match '\[RC18\]') "M4-03a unit suite actually executed RC18"
} else {
    Test-Condition $false "M4-03a renderer-correctness unit build failed"
}

$status = Invoke-BuildStep -Check -RendererCorrectnessIntegrationTest
Test-Condition ($status -eq 0) "M4-03a renderer-correctness integration syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -RendererCorrectnessIntegrationTest
Test-Condition ($status -eq 0) "M4-03a renderer-correctness integration build exits with 0 (got $status)"
$rendererCorrectnessExe = Join-Path $repoRoot 'build\DoomPB-M4RendererCorrectnessTests.exe'
Test-Condition (Test-Path -LiteralPath $rendererCorrectnessExe -PathType Leaf) "M4-03a renderer-correctness integration output exists"
if ($status -eq 0 -and (Test-Path -LiteralPath $rendererCorrectnessExe -PathType Leaf)) {
    $rendererCorrectnessOutput = & $rendererCorrectnessExe 2>&1 | Out-String
    $status = $LASTEXITCODE
    Test-Condition ($status -eq 0) "M4-03a RI01-RI03 synthetic integration exits with 0 (got $status)"
    Test-Condition ($rendererCorrectnessOutput -match '(?m)^RESULT: PASS') "M4-03a RI01-RI03 reports PASS"
    Test-Condition ($rendererCorrectnessOutput -match 'Cases: 3, assertions: 73, failures: 0') "M4-03a integration runs 3 cases/73 assertions/0 failures"
    Test-Condition ($rendererCorrectnessOutput -match 'RI01 full-frame hash equals independent oracle') "M4-03a RI01 independent full-frame oracle matches"
    Test-Condition ($rendererCorrectnessOutput -match 'RI02 closed-door source-overlap count equals oracle') "M4-03a RI02 independent overlap count matches"
    Test-Condition ($rendererCorrectnessOutput -match 'RI03 frozen PI01/T01 combined hash preserved') "M4-03a RI03 legacy hash preserved"
} else {
    Test-Condition $false "M4-03a renderer-correctness integration build failed"
}

$status = Invoke-BuildStep -Check -RendererReplayIwadTest
Test-Condition ($status -eq 0) "M4-03a owner replay syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -RendererReplayIwadTest
Test-Condition ($status -eq 0) "M4-03a owner replay build exits with 0 (got $status)"
$rendererReplayExe = Join-Path $repoRoot 'build\DoomPB-M4RendererReplayIwadTests.exe'
Test-Condition (Test-Path -LiteralPath $rendererReplayExe -PathType Leaf) "M4-03a owner replay output exists"
$status = Invoke-BuildStep -Check -RendererSweepIwadTest
Test-Condition ($status -eq 0) "M4-03a renderer sweep syntax check exits with 0 (got $status)"
$status = Invoke-BuildStep -RendererSweepIwadTest
Test-Condition ($status -eq 0) "M4-03a renderer sweep build exits with 0 (got $status)"
$rendererSweepExe = Join-Path $repoRoot 'build\DoomPB-M4RendererSweepIwadTests.exe'
Test-Condition (Test-Path -LiteralPath $rendererSweepExe -PathType Leaf) "M4-03a renderer sweep output exists"

if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $replayNoPath = & $rendererReplayExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) "M4-03a RR replay exits with 0 without a path"
    Test-Condition ($replayNoPath -match 'NOT RUN') "M4-03a RR replay reports NOT RUN without a path"
    $sweepNoPath = & $rendererSweepExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) "M4-03a renderer sweep exits with 0 without a path"
    Test-Condition ($sweepNoPath -match 'NOT RUN') "M4-03a renderer sweep reports NOT RUN without a path"
} else {
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $replayOutput = & $rendererReplayExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "M4-03a RR01-RR05 owner replay exits with 0 (got $status)"
        Test-Condition ($replayOutput -match '(?m)^RESULT: PASS') "M4-03a RR01-RR05 reports PASS"
        Test-Condition ($replayOutput -match 'Cases: 6, assertions: 119, failures: 0') "M4-03a RR replay runs 6 cases/119 assertions/0 failures"
        Test-Condition ($replayOutput -match 'E1M6 independent clamp class/count equals production tally') "M4-03a RR05 independently classifies all out-of-post samples"
        Test-Condition ($replayOutput -match 'E4M3 .*closed-door source overlaps match expectation') "M4-03a RR02/RR03 source overlaps confirmed"
        Test-Condition ($replayOutput -match 'owner IWAD size unchanged') "M4-03a replay kept the owner IWAD read-only"
        $sweepOutput = & $rendererSweepExe $IwadPath 2>&1 | Out-String
        $status = $LASTEXITCODE
        Test-Condition ($status -eq 0) "M4-03a 288-scenario owner sweep exits with 0 (got $status)"
        Test-Condition ($sweepOutput -match 'scenarios=288 successes=288 failures=0') "M4-03a sweep reports 288/288 successful scenarios"
        Test-Condition ($sweepOutput -match 'RESULT: 1') "M4-03a sweep reports RESULT: 1"
        Test-Condition ($sweepOutput -match 'exactly 288 unique map/heading scenarios executed') "M4-03a sweep executed exactly 288 unique tuples"
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_renderer_sweep.csv') -PathType Leaf) "M4-03a sweep wrote local CSV under ignored build/"
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_renderer_sweep.jsonl') -PathType Leaf) "M4-03a sweep wrote local JSONL under ignored build/"
    }
}
Write-Host ''
Write-Host '== M4-04 sprite suites =='

$status = Invoke-BuildStep -Check -SpriteRenderTest
Test-Condition ($status -eq 0) 'M4-04 sprite unit source syntax check passes'
$status = Invoke-BuildStep -SpriteRenderTest
Test-Condition ($status -eq 0) 'M4-04 sprite unit test executable builds'
$spriteUnitExe = Join-Path $repoRoot 'build\DoomPB-M4SpriteUnitTests.exe'
$spriteUnitOutput = & $spriteUnitExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 SP01-SP64 unit suite exits with 0'
Test-Condition ($spriteUnitOutput -match 'cases=64 assertions=[0-9]+ failures=0') 'M4-04 SP01-SP64 unit suite reports 64 cases/0 failures'
Test-Condition ($spriteUnitOutput -match 'CASE SP01:') 'M4-04 unit suite actually executed SP01'
Test-Condition ($spriteUnitOutput -match 'CASE SP64:') 'M4-04 unit suite actually executed SP64'

$status = Invoke-BuildStep -Check -SpriteIntegrationTest
Test-Condition ($status -eq 0) 'M4-04 synthetic sprite integration source syntax check passes'
$status = Invoke-BuildStep -SpriteIntegrationTest
Test-Condition ($status -eq 0) 'M4-04 synthetic sprite integration executable builds'
$spriteIntegrationExe = Join-Path $repoRoot 'build\DoomPB-M4SpriteTests.exe'
$spriteIntegrationOutput = & $spriteIntegrationExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 SPI01-SPI04 synthetic integration exits with 0'
Test-Condition ($spriteIntegrationOutput -match 'cases=4 assertions=[0-9]+ failures=0') 'M4-04 SPI01-SPI04 reports 4 cases/0 failures'
Test-Condition ($spriteIntegrationOutput -match 'CASE SPI01:') 'M4-04 synthetic integration actually executed SPI01'
Test-Condition ($spriteIntegrationOutput -match 'CASE SPI02:') 'M4-04 synthetic integration actually executed SPI02'
Test-Condition ($spriteIntegrationOutput -match 'CASE SPI03:') 'M4-04 synthetic integration actually executed SPI03'
Test-Condition ($spriteIntegrationOutput -match 'CASE SPI04:') 'M4-04 synthetic integration actually executed SPI04'
Test-Condition ($spriteIntegrationOutput -match 'SPI02 sprite-behind partial masked call') 'M4-04 SPI02 exercises partial masked interleaving'
Test-Condition ($spriteIntegrationOutput -match 'A-B-A reopen reproduces scene A hash') 'M4-04 SPI04 exercises A-B-A lifecycle'

$status = Invoke-BuildStep -Check -SpriteIwadTest
Test-Condition ($status -eq 0) 'M4-04 owner sprite replay source syntax check passes'
$status = Invoke-BuildStep -SpriteIwadTest
Test-Condition ($status -eq 0) 'M4-04 owner sprite replay executable builds'
$spriteIwadExe = Join-Path $repoRoot 'build\DoomPB-M4SpriteIwadTests.exe'
$status = Invoke-BuildStep -Check -SpriteSweepIwadTest
Test-Condition ($status -eq 0) 'M4-04 sprite sweep source syntax check passes'
$status = Invoke-BuildStep -SpriteSweepIwadTest
Test-Condition ($status -eq 0) 'M4-04 sprite sweep executable builds'
$spriteSweepExe = Join-Path $repoRoot 'build\DoomPB-M4SpriteSweepIwadTests.exe'

if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $spriteIwadNoPath = & $spriteIwadExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 owner sprite replay exits with 0 without a path'
    Test-Condition ($spriteIwadNoPath -match 'NOT RUN') 'M4-04 owner sprite replay reports NOT RUN without a path'
    $spriteSweepNoPath = & $spriteSweepExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 sprite sweep exits with 0 without a path'
    Test-Condition ($spriteSweepNoPath -match 'NOT RUN') 'M4-04 sprite sweep reports NOT RUN without a path'
} else {
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $spriteIwadOutput = & $spriteIwadExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 SPR-I01..I05 owner replay exits with 0'
        Test-Condition ($spriteIwadOutput -match 'cases=5 assertions=[0-9]+ failures=0') 'M4-04 owner replay reports 5 cases/0 failures'
        Test-Condition ($spriteIwadOutput -match 'independent raw projections from THINGS/header/camera') 'M4-04 owner replay checked independent raw projections'
        Test-Condition ($spriteIwadOutput -match 'at least 6 opaque raw texels verified') 'M4-04 owner replay sampled opaque raw texels'
        Test-Condition ($spriteIwadOutput -match 'normal sector-lighting raw texel verified') 'M4-04 owner replay sampled a normal-lit raw texel'
        Test-Condition ($spriteIwadOutput -match 'fullbright raw texel verified') 'M4-04 owner replay sampled a fullbright raw texel'
        Test-Condition ($spriteIwadOutput -match 'flipped-sprite raw texel verified') 'M4-04 owner replay sampled a flipped raw texel'
        Test-Condition ($spriteIwadOutput -match 'transparent PATCH holes verified separately') 'M4-04 owner replay verified PATCH holes separately'
        Test-Condition ($spriteIwadOutput -match 'wall/drawseg-occluded pixels verified separately') 'M4-04 owner replay verified drawseg occlusion separately'
        Test-Condition ($spriteIwadOutput -match 'real fuzz pixels drawn') 'M4-04 owner replay found a real Spectre view'
        Test-Condition ($spriteIwadOutput -match 'repeat frame resets fuzzpos to 0') 'M4-04 owner fuzz replay resets fuzzpos'
        Test-Condition ($spriteIwadOutput -match 'stage 3 leaves all 64000 target bytes unchanged') 'M4-04 owner full frame rollback preserves target bytes'
        Test-Condition ($spriteIwadOutput -match 'zero-visible sprite frame equals legacy masked frame') 'M4-04 zero-visible sprite frame equals legacy masked frame'
        Test-Condition ($spriteIwadOutput -match 'owner IWAD identity unchanged') 'M4-04 owner replay kept the IWAD read-only'
        $spriteSweepOutput = & $spriteSweepExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-04 sprite-enabled sweep exits with 0'
        Test-Condition ($spriteSweepOutput -match 'scenarios=288 successes=288 failures=0') 'M4-04 sprite sweep reports 288/288 successful scenarios'
        Test-Condition ($spriteSweepOutput -match 'RESULT: 1') 'M4-04 sprite sweep reports RESULT: 1'
        Test-Condition ($spriteSweepOutput -match 'fuzz=4') 'M4-04 sprite sweep observed real Spectre scenes'
        Test-Condition ($spriteSweepOutput -match 'interleave=13') 'M4-04 sprite sweep observed masked interleaving scenes'
        Test-Condition ($spriteSweepOutput -match 'interleave_zero_columns=0') 'M4-04 sprite sweep interleaving always consumed pending columns'
        Test-Condition ($spriteSweepOutput -match 'zero_visible=116') 'M4-04 sprite sweep observed zero-visible sprite scenes'
        Test-Condition ($spriteSweepOutput -match 'clamp=2 sprite_clamp_scenarios=1 masked_clamp_scenarios=1') 'M4-04 sprite sweep reported separate sprite/masked clamp scenarios'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_sprite_sweep.csv') -PathType Leaf) 'M4-04 sweep wrote local CSV under ignored build/'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_sprite_sweep.jsonl') -PathType Leaf) 'M4-04 sweep wrote local JSONL under ignored build/'
    }
}

$status = Invoke-BuildStep -Check -PSpriteTest
Test-Condition ($status -eq 0) 'M4-05 PSprite unit source syntax check passes'
$status = Invoke-BuildStep -PSpriteTest
Test-Condition ($status -eq 0) 'M4-05 PSprite unit executable builds'
$pspriteUnitExe = Join-Path $repoRoot 'build\DoomPB-M4PSpriteUnitTests.exe'
$pspriteUnitOutput = & $pspriteUnitExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 PW01-PW56 unit suite exits with 0'
Test-Condition ($pspriteUnitOutput -match 'cases=56 assertions=[0-9]+ failures=0') 'M4-05 PW01-PW56 reports 56 cases/0 failures'
Test-Condition ($pspriteUnitOutput -match 'PW45') 'M4-05 unit suite executed the exact-frame case'
Test-Condition ($pspriteUnitOutput -match 'PW55') 'M4-05 unit suite executed the fuzz-phase case'

$status = Invoke-BuildStep -Check -PSpriteIntegrationTest
Test-Condition ($status -eq 0) 'M4-05 PSprite synthetic integration source syntax check passes'
$status = Invoke-BuildStep -PSpriteIntegrationTest
Test-Condition ($status -eq 0) 'M4-05 PSprite synthetic integration executable builds'
$pspriteIntegrationExe = Join-Path $repoRoot 'build\DoomPB-M4PSpriteTests.exe'
$pspriteIntegrationOutput = & $pspriteIntegrationExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 PIW01-PIW04 synthetic integration exits with 0'
Test-Condition ($pspriteIntegrationOutput -match 'cases=4 assertions=[0-9]+ failures=0') 'M4-05 PIW01-PIW04 reports 4 cases/0 failures'

$status = Invoke-BuildStep -Check -PSpriteIwadTest
Test-Condition ($status -eq 0) 'M4-05 owner PSprite replay source syntax check passes'
$status = Invoke-BuildStep -PSpriteIwadTest
Test-Condition ($status -eq 0) 'M4-05 owner PSprite replay executable builds'
$pspriteIwadExe = Join-Path $repoRoot 'build\DoomPB-M4PSpriteIwadTests.exe'
$status = Invoke-BuildStep -Check -PSpriteSweepIwadTest
Test-Condition ($status -eq 0) 'M4-05 PSprite sweep source syntax check passes'
$status = Invoke-BuildStep -PSpriteSweepIwadTest
Test-Condition ($status -eq 0) 'M4-05 PSprite sweep executable builds'
$pspriteSweepExe = Join-Path $repoRoot 'build\DoomPB-M4PSpriteSweepIwadTests.exe'

if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $pspriteIwadNoPath = & $pspriteIwadExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 owner PSprite replay exits with 0 without a path'
    Test-Condition ($pspriteIwadNoPath -match 'NOT RUN') 'M4-05 owner PSprite replay reports NOT RUN without a path'
    $pspriteSweepNoPath = & $pspriteSweepExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 PSprite sweep exits with 0 without a path'
    Test-Condition ($pspriteSweepNoPath -match 'NOT RUN') 'M4-05 PSprite sweep reports NOT RUN without a path'
} else {
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $pspriteIwadOutput = & $pspriteIwadExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 PWR01-PWR06 owner replay exits with 0'
        Test-Condition ($pspriteIwadOutput -match 'cases=6 assertions=[0-9]+ failures=0') 'M4-05 owner replay reports 6 cases/0 failures'
        Test-Condition ($pspriteIwadOutput -match 'pistol ready-only all 64000 bytes equal raw oracle') 'M4-05 owner raw oracle matched pistol ready-only full frame'
        Test-Condition ($pspriteIwadOutput -match 'pistol\+flash all 64000 bytes equal raw oracle') 'M4-05 owner raw oracle matched pistol+flash full frame'
        Test-Condition ($pspriteIwadOutput -match 'RAWREADY SAWG state=67 frame=2 flip=0 patch=1075 \(SAWGC0\)') 'M4-05 owner raw oracle inspected chainsaw frame 2'
        Test-Condition ($pspriteIwadOutput -match 'RAWFLASH BFGF state=88 frame=0 flip=0 patch=1174') 'M4-05 owner raw oracle inspected bfg flash'
        Test-Condition ($pspriteIwadOutput -match 'ordered raw COLORMAP\[6\]/neighbour/phase reads match') 'M4-05 owner fuzz probe verified raw COLORMAP[6]'
        Test-Condition ($pspriteIwadOutput -match 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083') 'M4-05 owner replay used the known read-only IWAD'
        $pspriteSweepOutput = & $pspriteSweepExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-05 PSprite-enabled sweep exits with 0'
        Test-Condition ($pspriteSweepOutput -match 'scenarios=288 failures=0') 'M4-05 PSprite sweep reports 288/288 scenarios'
        Test-Condition ($pspriteSweepOutput -match 'cases=36') 'M4-05 PSprite sweep reports 36 harness cases'
        Test-Condition ($pspriteSweepOutput -match 'max_cache_posts=63') 'M4-05 PSprite sweep observed the selected pistol cache maximum'
    }
}

Write-Host '== M4-06 animation suites =='

$status = Invoke-BuildStep -Check -AnimationTest
Test-Condition ($status -eq 0) 'M4-06 animation unit source syntax check passes'
$status = Invoke-BuildStep -AnimationTest
Test-Condition ($status -eq 0) 'M4-06 animation unit executable builds'
$animationUnitExe = Join-Path $repoRoot 'build\DoomPB-M4AnimationUnitTests.exe'
$animationUnitOutput = & $animationUnitExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 AN01-AN56 unit suite exits with 0'
Test-Condition ($animationUnitOutput -match 'cases=56 assertions=[0-9]+ failures=0') 'M4-06 AN01-AN56 reports 56 cases/0 failures'
Test-Condition ($animationUnitOutput -match 'AN17') 'M4-06 unit suite executed the base=5 phase case'
Test-Condition ($animationUnitOutput -match 'AN41') 'M4-06 unit suite executed the masked height case'

$status = Invoke-BuildStep -Check -AnimationIntegrationTest
Test-Condition ($status -eq 0) 'M4-06 animation synthetic integration source syntax check passes'
$status = Invoke-BuildStep -AnimationIntegrationTest
Test-Condition ($status -eq 0) 'M4-06 animation synthetic integration executable builds'
$animationIntegrationExe = Join-Path $repoRoot 'build\DoomPB-M4AnimationTests.exe'
$animationIntegrationOutput = & $animationIntegrationExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 ANI01-ANI04 synthetic integration exits with 0'
Test-Condition ($animationIntegrationOutput -match 'cases=4 assertions=[0-9]+ failures=0') 'M4-06 ANI01-ANI04 reports 4 cases/0 failures'

$status = Invoke-BuildStep -Check -AnimationIwadTest
Test-Condition ($status -eq 0) 'M4-06 owner animation replay source syntax check passes'
$status = Invoke-BuildStep -AnimationIwadTest
Test-Condition ($status -eq 0) 'M4-06 owner animation replay executable builds'
$animationIwadExe = Join-Path $repoRoot 'build\DoomPB-M4AnimationIwadTests.exe'
$status = Invoke-BuildStep -Check -AnimationSweepIwadTest
Test-Condition ($status -eq 0) 'M4-06 animation sweep source syntax check passes'
$status = Invoke-BuildStep -AnimationSweepIwadTest
Test-Condition ($status -eq 0) 'M4-06 animation sweep executable builds'
$animationSweepExe = Join-Path $repoRoot 'build\DoomPB-M4AnimationSweepIwadTests.exe'

if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $animationIwadNoPath = & $animationIwadExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 owner replay exits with 0 without a path'
    Test-Condition ($animationIwadNoPath -match 'NOT RUN') 'M4-06 owner replay reports NOT RUN without a path'
    $animationSweepNoPath = & $animationSweepExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 animation sweep exits with 0 without a path'
    Test-Condition ($animationSweepNoPath -match 'NOT RUN') 'M4-06 animation sweep reports NOT RUN without a path'
} else {
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $animationIwadOutput = & $animationIwadExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 ANR01-ANR06 owner replay exits with 0'
        Test-Condition ($animationIwadOutput -match 'cases=6 assertions=[0-9]+ failures=0') 'M4-06 owner replay reports 6 cases/0 failures'
        Test-Condition ($animationIwadOutput -match 'ACTIVE cycles=13 texture=9 flat=4 skipped=9 global_lcm=96') 'M4-06 independent raw audit resolved the owner cycles'
        Test-Condition ($animationIwadOutput -match 'POSITIVE wall scene') 'M4-06 owner replay found a positive animated wall scene'
        Test-Condition ($animationIwadOutput -match 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083') 'M4-06 owner replay used the known read-only IWAD'
        $animationSweepOutput = & $animationSweepExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-06 animation-enabled sweep exits with 0'
        Test-Condition ($animationSweepOutput -match 'scenarios=576 failures=0') 'M4-06 animation sweep covers 576/576 tuples'
        Test-Condition ($animationSweepOutput -match 'cases=36') 'M4-06 animation sweep reports 36 harness cases'
        Test-Condition ($animationSweepOutput -match 'repeat_renders=576') 'M4-06 animation sweep repeated every scenario'
        Test-Condition ($animationSweepOutput -match 'pending_bad=0') 'M4-06 animation sweep consumed all masked columns'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_animation_sweep.csv') -PathType Leaf) 'M4-06 sweep wrote local CSV under ignored build/'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_animation_sweep.jsonl') -PathType Leaf) 'M4-06 sweep wrote local JSONL under ignored build/'
    }
}

Write-Host '== M5-01 tic scheduler/loop suites =='

$status = Invoke-BuildStep -Check -TicTest
Test-Condition ($status -eq 0) 'M5-01 tic scheduler unit source syntax check passes'
$status = Invoke-BuildStep -TicTest
Test-Condition ($status -eq 0) 'M5-01 tic scheduler unit executable builds'
Test-Condition (Test-Path -LiteralPath $ticTestExe -PathType Leaf) 'M5-01 tic scheduler unit executable exists'
$ticUnitOutput = & $ticTestExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M5-01 TIC01-TIC48 unit suite exits with 0'
Test-Condition ($ticUnitOutput -match 'cases=48 assertions=[0-9]+ failures=0') 'M5-01 unit suite reports 48 cases/0 failures'
Test-Condition ($ticUnitOutput -match 'CASE TIC01') 'M5-01 unit suite executed TIC01'
Test-Condition ($ticUnitOutput -match 'CASE TIC24') 'M5-01 unit suite executed TIC24'
Test-Condition ($ticUnitOutput -match 'CASE TIC46') 'M5-01 unit suite executed TIC46 fixture replay'
Test-Condition ($ticUnitOutput -match 'CASE TIC48') 'M5-01 unit suite executed TIC48'

$status = Invoke-BuildStep -Check -TicIntegrationTest
Test-Condition ($status -eq 0) 'M5-01 tic integration source syntax check passes'
$status = Invoke-BuildStep -TicIntegrationTest
Test-Condition ($status -eq 0) 'M5-01 tic integration executable builds'
Test-Condition (Test-Path -LiteralPath $ticIntegrationTestExe -PathType Leaf) 'M5-01 tic integration executable exists'
$ticIntegrationOutput = & $ticIntegrationTestExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M5-01 TLI01-TLI04 integration suite exits with 0'
Test-Condition ($ticIntegrationOutput -match 'cases=4 assertions=[0-9]+ failures=0') 'M5-01 integration suite reports 4 cases/0 failures'
Test-Condition ($ticIntegrationOutput -match 'CASE TLI01') 'M5-01 integration suite executed TLI01'
Test-Condition ($ticIntegrationOutput -match 'CASE TLI02') 'M5-01 integration suite executed TLI02'
Test-Condition ($ticIntegrationOutput -match 'CASE TLI03') 'M5-01 integration suite executed TLI03'
Test-Condition ($ticIntegrationOutput -match 'CASE TLI04') 'M5-01 integration suite executed TLI04'

$status = Invoke-BuildStep -Check -TicIwadTest
Test-Condition ($status -eq 0) 'M5-01 owner tic replay source syntax check passes'
$status = Invoke-BuildStep -TicIwadTest
Test-Condition ($status -eq 0) 'M5-01 owner tic replay executable builds'
Test-Condition (Test-Path -LiteralPath $ticIwadTestExe -PathType Leaf) 'M5-01 owner tic replay executable exists'
$ticBadPath = & $ticIwadTestExe 'definitely-missing-doompb.wad' 2>&1 | Out-String
$ticBadStatus = $LASTEXITCODE
Test-Condition ($ticBadStatus -eq 1) 'M5-01 owner harness rejects invalid supplied path with exit 1'
Test-Condition ($ticBadPath -match 'does not exist') 'M5-01 owner harness diagnostics invalid path'
if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $ticIwadNoPath = & $ticIwadTestExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M5-01 owner harness exits 0 without a path'
    Test-Condition ($ticIwadNoPath -match 'NOT RUN') 'M5-01 owner harness reports NOT RUN without a path'
    Test-Condition ($ticIwadNoPath -match 'cases=0 assertions=0 failures=0') 'M5-01 owner harness reports 0/0 without a path'
} else {
    Test-Condition (Test-Path -LiteralPath $IwadPath -PathType Leaf) 'explicit owner IWAD path exists for M5-01'
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $ticIwadOutput = & $ticIwadTestExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M5-01 TLR01-TLR02 owner replay exits with 0'
        Test-Condition ($ticIwadOutput -match 'cases=2 assertions=[0-9]+ failures=0') 'M5-01 owner replay reports 2 cases/0 failures'
        Test-Condition ($ticIwadOutput -match 'ACTIVE cycles=13 texture=9 flat=4 skipped=9 global_lcm=96') 'M5-01 independent raw audit resolved owner 13 cycles/LCM96'
        Test-Condition ($ticIwadOutput -match 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083') 'M5-01 owner replay used known read-only IWAD'
        Test-Condition ($ticIwadOutput -match 'owner IWAD size/MD5 unchanged read-only') 'M5-01 owner replay verified IWAD unchanged'
    }
}

Write-Host '== M4-07 release suites =='

$status = Invoke-BuildStep -Check -ReleaseTest
Test-Condition ($status -eq 0) 'M4-07 release unit source syntax check passes'
$status = Invoke-BuildStep -ReleaseTest
Test-Condition ($status -eq 0) 'M4-07 release unit executable builds'
Test-Condition (Test-Path -LiteralPath $releaseTestExe -PathType Leaf) 'M4-07 release unit executable exists'
$releaseUnitOutput = & $releaseTestExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 MR4-01..MR4-40 unit suite exits with 0'
Test-Condition ($releaseUnitOutput -match 'Cases: 40, assertions: 504, failures: 0') 'M4-07 release unit suite runs 40 cases/504 assertions/0 failures'
Test-Condition ($releaseUnitOutput -match '\[MR4-01\]') 'M4-07 unit suite executed MR4-01'
Test-Condition ($releaseUnitOutput -match '\[MR4-40\]') 'M4-07 unit suite executed MR4-40'

$status = Invoke-BuildStep -Check -ReleaseIntegrationTest
Test-Condition ($status -eq 0) 'M4-07 release integration source syntax check passes'
$status = Invoke-BuildStep -ReleaseIntegrationTest
Test-Condition ($status -eq 0) 'M4-07 release integration executable builds'
Test-Condition (Test-Path -LiteralPath $releaseIntegrationTestExe -PathType Leaf) 'M4-07 release integration executable exists'
$releaseIntegrationOutput = & $releaseIntegrationTestExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 MRI01..MRI04 synthetic integration exits with 0'
Test-Condition ($releaseIntegrationOutput -match 'Cases: 4, assertions: 125, failures: 0') 'M4-07 release integration runs 4 cases/125 assertions/0 failures'
Test-Condition ($releaseIntegrationOutput -match '\[MRI01\]') 'M4-07 integration executed MRI01'
Test-Condition ($releaseIntegrationOutput -match '\[MRI04\]') 'M4-07 integration executed MRI04'

$status = Invoke-BuildStep -Check -ReleaseIwadTest
Test-Condition ($status -eq 0) 'M4-07 owner release source syntax check passes'
$status = Invoke-BuildStep -ReleaseIwadTest
Test-Condition ($status -eq 0) 'M4-07 owner release executable builds'
Test-Condition (Test-Path -LiteralPath $releaseIwadTestExe -PathType Leaf) 'M4-07 owner release executable exists'
$status = Invoke-BuildStep -Check -CameraSweepIwadTest
Test-Condition ($status -eq 0) 'M4-07 interior camera sweep source syntax check passes'
$status = Invoke-BuildStep -CameraSweepIwadTest
Test-Condition ($status -eq 0) 'M4-07 interior camera sweep executable builds'
Test-Condition (Test-Path -LiteralPath $cameraSweepIwadTestExe -PathType Leaf) 'M4-07 interior camera sweep executable exists'

if ([string]::IsNullOrWhiteSpace($IwadPath)) {
    $releaseIwadNoPath = & $releaseIwadTestExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 MRR owner release exits with 0 without a path'
    Test-Condition ($releaseIwadNoPath -match 'NOT RUN') 'M4-07 MRR owner release reports NOT RUN without a path'
    $cameraSweepNoPath = & $cameraSweepIwadTestExe 2>&1 | Out-String
    Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 interior camera sweep exits with 0 without a path'
    Test-Condition ($cameraSweepNoPath -match 'NOT RUN') 'M4-07 interior camera sweep reports NOT RUN without a path'
} else {
    if (Test-Path -LiteralPath $IwadPath -PathType Leaf) {
        $releaseIwadOutput = & $releaseIwadTestExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 MRR01..MRR06 owner release exits with 0'
        Test-Condition ($releaseIwadOutput -match 'cases=6 assertions=[0-9]+ failures=0') 'M4-07 owner release reports 6 cases/0 failures'
        Test-Condition ($releaseIwadOutput -match 'D1 exact legacy hash 466B9729EBBE2C09 preserved') 'M4-07 MRR01 replayed D1 exact hash'
        Test-Condition ($releaseIwadOutput -match 'D4 exact legacy hash B13C89D757E4552B preserved') 'M4-07 MRR01 replayed D4 exact hash'
        Test-Condition ($releaseIwadOutput -match 'E1M6 h=\$40000000 replay 40 clamps matches raw PATCH count') 'M4-07 MRR03 replayed E1M6 raw clamps'
        Test-Condition ($releaseIwadOutput -match 'E1M5 world fuzz 11, PSprite phase 11->48 with 2037 writes') 'M4-07 MRR03 verified E1M5 fuzz continuity'
        Test-Condition ($releaseIwadOutput -match 'ordered first-256 PSprite fuzz region equals independent replay') 'M4-07 MRR03 independently replayed fuzz writes'
        Test-Condition ($releaseIwadOutput -match 'E3M6 raw=76 \(LAVA4\) t0=73 \(LAVA1\) t8=74 \(LAVA2\)') 'M4-07 MRR04 verified E3M6 LAVA4 animation mapping'
        Test-Condition ($releaseIwadOutput -match 'IWAD size=12408292 md5=c4fe9fd920207691a9f493668e0a2083') 'M4-07 MRR used the known read-only IWAD'
        $cameraSweepOutput = & $cameraSweepIwadTestExe $IwadPath 2>&1 | Out-String
        Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 interior camera sweep exits with 0'
        Test-Condition ($cameraSweepOutput -match 'scenarios=576 success=576 failed_tuples=0 selected_positions=72 repeat_equal=576') 'M4-07 interior camera sweep 576/576 selected tuples deterministic'
        Test-Condition ($cameraSweepOutput -match 'cases=36 assertions=[0-9]+ failures=0') 'M4-07 interior camera sweep reports 36 harness cases/0 failures'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_camera_sweep.csv') -PathType Leaf) 'M4-07 camera sweep wrote ignored CSV'
        Test-Condition (Test-Path -LiteralPath (Join-Path $repoRoot 'build\m4_camera_sweep.jsonl') -PathType Leaf) 'M4-07 camera sweep wrote ignored JSONL'
    }
}

$status = Invoke-BuildStep -Check -ReleaseBenchmark
Test-Condition ($status -eq 0) 'M4-07 release benchmark source syntax check passes'
$status = Invoke-BuildStep -ReleaseBenchmark
Test-Condition ($status -eq 0) 'M4-07 release benchmark executable builds'
Test-Condition (Test-Path -LiteralPath $releaseBenchmarkExe -PathType Leaf) 'M4-07 release benchmark executable exists'
$releaseBenchmarkOutput = & $releaseBenchmarkExe 2>&1 | Out-String
Test-Condition ($LASTEXITCODE -eq 0) 'M4-07 BEN4-01 synthetic benchmark exits with 0'
Test-Condition ($releaseBenchmarkOutput -match 'Cases: 1, assertions: 14, failures: 0') 'M4-07 BEN4-01 reports 1 case/14 assertions/0 failures'
Test-Condition ($releaseBenchmarkOutput -match 'BEN4 cold: warmups=2 measured=11') 'M4-07 BEN4 cold timing sample counts recorded'
Test-Condition ($releaseBenchmarkOutput -match 'BEN4 warm: warmups=20 measured=100') 'M4-07 BEN4 warm timing sample counts recorded'
Test-Condition ($releaseBenchmarkOutput -match 'BEN4 convert3x: warmups=20 measured=100') 'M4-07 BEN4 conversion timing recorded separately'

Write-Host '== Smoke tests =='


$result = Invoke-DoomPB -Arguments @('--version')
Test-Condition ($result.ExitCode -eq 0) "--version exits with 0 (got $($result.ExitCode))"
Test-Condition ($result.Output -match '(?m)^DoomPB 0\.4\.0\s*$') "--version prints 'DoomPB 0.4.0' (got: $($result.Output.Trim()))"

$result = Invoke-DoomPB -Arguments @('--help')
Test-Condition ($result.ExitCode -eq 0) "--help exits with 0 (got $($result.ExitCode))"
Test-Condition ($result.Output -match '(?m)^Usage:') "--help prints a usage line"
Test-Condition ($result.Output -match '--version') "--help documents --version"
Test-Condition ($result.Output -match '--help') "--help documents --help"
Test-Condition ($result.Output -match '--show-planes') "--help documents --show-planes M4-01 preview"
Test-Condition ($result.Output -match '--show-sky') "--help documents --show-sky M4-02 preview"
Test-Condition ($result.Output -match '--show-masked') "--help documents --show-masked M4-03 preview"
Test-Condition ($result.Output -match '--show-sprites') "--help documents --show-sprites M4-04 preview"
Test-Condition ($result.Output -match '--show-weapon') "--help documents --show-weapon M4-05 preview"
Test-Condition ($result.Output -match '--weapon-flash') "--help documents --weapon-flash diagnostic"

$result = Invoke-DoomPB -Arguments @('--help')
Test-Condition ($result.Output -match '--leveltime') '--help documents the M4-06 --leveltime option'

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '0')
Test-Condition ($result.ExitCode -eq 1) '--leveltime 0 is accepted and reaches WAD open (exit 1)'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '2147483647')
Test-Condition ($result.ExitCode -eq 1) '--leveltime 2147483647 is accepted and reaches WAD open (exit 1)'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '-1')
Test-Condition ($result.ExitCode -eq 2) 'negative --leveltime exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '2147483648')
Test-Condition ($result.ExitCode -eq 2) 'overflowing --leveltime exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '1.5')
Test-Condition ($result.ExitCode -eq 2) 'fractional --leveltime exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '8x')
Test-Condition ($result.ExitCode -eq 2) 'junk --leveltime exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime')
Test-Condition ($result.ExitCode -eq 2) 'missing --leveltime value exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--leveltime', '8', '--leveltime', '8')
Test-Condition ($result.ExitCode -eq 2) 'duplicate --leveltime exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-walls', 'E1M1', '--leveltime', '8')
Test-Condition ($result.ExitCode -eq 2) '--leveltime with --show-walls exits with 2'
$result = Invoke-DoomPB -Arguments @('--leveltime', '8')
Test-Condition ($result.ExitCode -eq 2) '--leveltime without a render mode exits with 2'

$result = Invoke-DoomPB -Arguments @('--show-sprites')
Test-Condition ($result.ExitCode -eq 2) "--show-sprites without --iwad exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires') "--show-sprites without --iwad produces a requirement diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-weapon')
Test-Condition ($result.ExitCode -eq 2) "--show-weapon without --iwad exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires') "--show-weapon without --iwad produces a requirement diagnostic"

$result = Invoke-DoomPB -Arguments @('--weapon', 'pistol')
Test-Condition ($result.ExitCode -eq 2) "--weapon without --show-weapon exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-sprites', 'E1M1')
Test-Condition ($result.ExitCode -eq 1) "--show-sprites with a missing WAD exits with 1 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--show-masked', 'E1M1', '--show-sprites', 'E1M1')
Test-Condition ($result.ExitCode -eq 2) "--show-masked/--show-sprites conflict exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'may be used') "--show-sprites conflict produces the exclusivity diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-sprites', 'E1M1', '--show-sprites', 'E1M2')
Test-Condition ($result.ExitCode -eq 2) "duplicate --show-sprites exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @()
Test-Condition ($result.ExitCode -eq 0) 'startup without arguments exits with 0'
Test-Condition ($result.Output -match 'not implemented') 'startup without arguments reports the bootstrap status'

$result = Invoke-DoomPB -Arguments @('--definitely-not-an-option')
Test-Condition ($result.ExitCode -eq 2) "unknown option exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'unknown option') 'unknown option produces a diagnostic'

$result = Invoke-DoomPB -Arguments @('--version', 'extra')
Test-Condition ($result.ExitCode -eq 2) "too many arguments exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--lump-info')
Test-Condition ($result.ExitCode -eq 2) "--lump-info without a name exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--lump-info', 'PLAYPAL')
Test-Condition ($result.ExitCode -eq 1) "--lump-info with a missing WAD exits with 1 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--dump-info', '--lump-info', 'PLAYPAL')
Test-Condition ($result.ExitCode -eq 2) "--dump-info and --lump-info conflict exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--show-title')
Test-Condition ($result.ExitCode -eq 2) "--show-title without --iwad exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-title')
Test-Condition ($result.ExitCode -eq 1) "--show-title with a missing WAD exits with 1 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--dump-info', '--show-title')
Test-Condition ($result.ExitCode -eq 2) "--dump-info and --show-title conflict exits with 2 (got $($result.ExitCode))"

$result = Invoke-DoomPB -Arguments @('--show-planes')
Test-Condition ($result.ExitCode -eq 2) "--show-planes without --iwad exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires') "--show-planes without --iwad produces a requirement diagnostic"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes')
Test-Condition ($result.ExitCode -eq 2) "--show-planes without a map name exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires a map name') "--show-planes without a map name produces a diagnostic"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1')
Test-Condition ($result.ExitCode -eq 1) "--show-planes with a missing WAD exits with 1 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'Cannot open WAD') "--show-planes with a missing WAD reports the WAD error"

$result = Invoke-DoomPB -Arguments @('--show-planes', 'E1M1', '--show-walls', 'E1M1')
Test-Condition ($result.ExitCode -eq 2) "--show-planes with --show-walls conflict exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'may be used') "--show-planes conflict produces the exclusivity diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-planes', 'E1M1', '--show-planes', 'E1M2')
Test-Condition ($result.ExitCode -eq 2) "duplicate --show-planes exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'duplicate') "duplicate --show-planes produces the duplicate diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-planes', 'E1M1', 'extra')
Test-Condition ($result.ExitCode -eq 2) "--show-planes with an extra argument exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'unknown option') "--show-planes extra argument produces the unknown-option diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-sky')
Test-Condition ($result.ExitCode -eq 2) "--show-sky without --iwad exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires') "--show-sky without --iwad produces a requirement diagnostic"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-sky')
Test-Condition ($result.ExitCode -eq 2) "--show-sky without a map name exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'requires a map name') "--show-sky without a map name produces a diagnostic"

$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-sky', 'E1M1')
Test-Condition ($result.ExitCode -eq 1) "--show-sky with a missing WAD exits with 1 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'Cannot open WAD') "--show-sky with a missing WAD reports the WAD error"

$result = Invoke-DoomPB -Arguments @('--show-sky', 'E1M1', '--show-planes', 'E1M1')
Test-Condition ($result.ExitCode -eq 2) "--show-sky with --show-planes conflict exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'may be used') "--show-sky conflict produces the exclusivity diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-sky', 'E1M1', '--show-sky', 'E1M2')
Test-Condition ($result.ExitCode -eq 2) "duplicate --show-sky exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'duplicate') "duplicate --show-sky produces the duplicate diagnostic"

$result = Invoke-DoomPB -Arguments @('--show-sky', 'E1M1', 'extra')
Test-Condition ($result.ExitCode -eq 2) "--show-sky with an extra argument exits with 2 (got $($result.ExitCode))"
Test-Condition ($result.Output -match 'unknown option') "--show-sky extra argument produces the unknown-option diagnostic"

$result = Invoke-DoomPB -Arguments @('--help')
Test-Condition ($result.Output -match '--frame-out') '--help documents the M4-07 --frame-out option'
$frameOutCli = Join-Path $repoRoot 'build\m4_07_frame_out_cli.bin'
if (Test-Path -LiteralPath $frameOutCli) { Remove-Item -LiteralPath $frameOutCli -Force }
$result = Invoke-DoomPB -Arguments @('--frame-out')
Test-Condition ($result.ExitCode -eq 2) '--frame-out without arguments exits with 2'
$result = Invoke-DoomPB -Arguments @('--frame-out', $frameOutCli)
Test-Condition ($result.ExitCode -eq 2) '--frame-out without a renderer mode exits with 2'
$result = Invoke-DoomPB -Arguments @('--dump-info', '--frame-out', $frameOutCli)
Test-Condition ($result.ExitCode -eq 2) '--frame-out with metadata command exits with 2'
$result = Invoke-DoomPB -Arguments @('--show-title', '--frame-out', $frameOutCli)
Test-Condition ($result.ExitCode -eq 2) '--frame-out with --show-title exits with 2'
$result = Invoke-DoomPB -Arguments @('--show-planes', 'E1M1', '--frame-out')
Test-Condition ($result.ExitCode -eq 2) '--frame-out missing path exits with 2'
$result = Invoke-DoomPB -Arguments @('--show-planes', 'E1M1', '--frame-out', $frameOutCli, '--frame-out', ($frameOutCli + '.2'))
Test-Condition ($result.ExitCode -eq 2) 'duplicate --frame-out exits with 2'
$result = Invoke-DoomPB -Arguments @('--show-walls', 'E1M1', '--frame-out', $frameOutCli, '--leveltime', '0')
Test-Condition ($result.ExitCode -eq 2) '--frame-out with invalid --leveltime combination exits with 2'
$result = Invoke-DoomPB -Arguments @('--iwad', 'definitely-missing-doompb.wad', '--show-planes', 'E1M1', '--frame-out', $frameOutCli)
Test-Condition ($result.ExitCode -eq 1) '--frame-out with missing WAD exits with 1'
Test-Condition (-not (Test-Path -LiteralPath $frameOutCli -PathType Leaf)) 'failed render does not create --frame-out file'

if (-not [string]::IsNullOrWhiteSpace($IwadPath) -and (Test-Path -LiteralPath $IwadPath -PathType Leaf)) {
    Write-Host ''
    Write-Host '== Optional IWAD CLI map-info regression =='
    foreach ($mapName in @('E1M1', 'E1M2', 'E4M1')) {
        $result = Invoke-DoomPB -Arguments @('--iwad', $IwadPath, '--map-info', $mapName)
        Test-Condition ($result.ExitCode -eq 0) "--map-info $mapName exits with 0 (got $($result.ExitCode))"
        Test-Condition ($result.Output -match ('(?m)^Map: ' + $mapName + '\s*$')) "--map-info $mapName prints canonical map identity"
        Test-Condition ($result.Output -match '(?m)^BSP root:') "--map-info $mapName reports its M2 BSP root"
        Test-Condition ($result.Output -match '(?m)^Validation: OK') "--map-info $mapName validates the level"
    }
    Write-Host ''
    Write-Host '== Optional IWAD CLI frame-out regression =='
    $frameOutCli = Join-Path $repoRoot 'build\m4 07 frame out cli.bin'
    if (Test-Path -LiteralPath $frameOutCli) { Remove-Item -LiteralPath $frameOutCli -Force }
    $result = Invoke-DoomPB -Arguments @('--iwad', $IwadPath, '--show-planes', 'E1M1', '--frame-out', $frameOutCli)
    Test-Condition ($result.ExitCode -eq 0) 'owner --frame-out show-planes exits with 0 without opening a GUI'
    Test-Condition ($result.Output -match 'Frame output: 64000 raw indexed palette bytes written') 'owner --frame-out reports 64000 raw bytes'
    Test-Condition ((Test-Path -LiteralPath $frameOutCli -PathType Leaf) -and ((Get-Item -LiteralPath $frameOutCli).Length -eq 64000)) 'owner --frame-out writes exactly 64000 bytes including spaces path'
    Test-Condition ($result.Output -match 'Frame hash \(FNV-1a64, 64000 palette bytes\): ([0-9A-F]{16})') 'owner --frame-out reports indexed frame hash'
    $result = Invoke-DoomPB -Arguments @('--iwad', $IwadPath, '--show-planes', 'E1M1', '--frame-out', $frameOutCli)
    Test-Condition ($result.ExitCode -eq 1) 'owner --frame-out existing destination exits with 1'
    Test-Condition ($result.Output -match 'already exists') 'owner --frame-out existing destination diagnostic names overwrite refusal'
    Test-Condition ((Get-Item -LiteralPath $frameOutCli).Length -eq 64000) 'owner existing --frame-out destination remains 64000 bytes'
    if (Test-Path -LiteralPath $frameOutCli) { Remove-Item -LiteralPath $frameOutCli -Force }
}

Write-Host ''
Write-Host '== M5-01 headless CLI / real monotonic clock =='

$result = Invoke-DoomPB -Arguments @('--help')
Test-Condition ($result.Output -match '--run-tics') '--help documents M5-01 --run-tics'
Test-Condition ($result.Output -match '--tic-window') '--help documents M5-01 --tic-window'

$invalidRunTicsCases = @(
    @{ Args = @('--run-tics'); Desc = 'missing --run-tics count' },
    @{ Args = @('--run-tics', ''); Desc = 'empty --run-tics value' },
    @{ Args = @('--run-tics', '0'); Desc = 'zero --run-tics' },
    @{ Args = @('--run-tics', '000'); Desc = 'leading-zero zero --run-tics' },
    @{ Args = @('--run-tics', '-1'); Desc = 'negative --run-tics' },
    @{ Args = @('--run-tics', '+1'); Desc = 'plus-signed --run-tics' },
    @{ Args = @('--run-tics', ' 1'); Desc = 'leading-space --run-tics' },
    @{ Args = @('--run-tics', '1 '); Desc = 'trailing-space --run-tics' },
    @{ Args = @('--run-tics', '1.0'); Desc = 'fractional --run-tics' },
    @{ Args = @('--run-tics', '1x'); Desc = 'junk-suffix --run-tics' },
    @{ Args = @('--run-tics', '3501'); Desc = 'above-max --run-tics' },
    @{ Args = @('--run-tics', '999999999999999999999999999999'); Desc = 'overflow --run-tics' },
    @{ Args = @('--run-tics', '1', '--run-tics', '2'); Desc = 'duplicate --run-tics' },
    @{ Args = @('--tic-window'); Desc = '--tic-window without --run-tics' },
    @{ Args = @('--run-tics', '5', '--tic-window', '--tic-window'); Desc = 'duplicate --tic-window' },
    @{ Args = @('--run-tics', '1', '--iwad', 'definitely-missing-doompb.wad', '--dump-info'); Desc = '--run-tics with --iwad/metadata' },
    @{ Args = @('--run-tics', '1', '--leveltime', '0'); Desc = '--run-tics with --leveltime' },
    @{ Args = @('--run-tics', '1', '--weapon', 'pistol'); Desc = '--run-tics with --weapon' },
    @{ Args = @('--run-tics', '1', '--weapon-flash'); Desc = '--run-tics with --weapon-flash' },
    @{ Args = @('--run-tics', '1', '--show-planes', 'E1M1'); Desc = '--run-tics with renderer mode' },
    @{ Args = @('--run-tics', '1', '--show-title'); Desc = '--run-tics with --show-title' },
    @{ Args = @('--run-tics', '1', '--map-info', 'E1M1'); Desc = '--run-tics with --map-info' },
    @{ Args = @('--run-tics', '1', '--dump-info'); Desc = '--run-tics with --dump-info' },
    @{ Args = @('--run-tics', '1', '--lump-info', 'PLAYPAL'); Desc = '--run-tics with --lump-info' }
)
foreach ($case in $invalidRunTicsCases) {
    $r = Invoke-DoomPB -Arguments $case.Args
    Test-Condition ($r.ExitCode -eq 2) "invalid CLI rejected with 2: $($case.Desc) (got $($r.ExitCode))"
}
$noTicFile = Join-Path $repoRoot 'build\m5_tic_no_output.bin'
if (Test-Path -LiteralPath $noTicFile) { Remove-Item -LiteralPath $noTicFile -Force }
$result = Invoke-DoomPB -Arguments @('--run-tics', '1', '--frame-out', $noTicFile)
Test-Condition ($result.ExitCode -eq 2) '--run-tics combined with --frame-out exits with 2'
Test-Condition (-not (Test-Path -LiteralPath $noTicFile -PathType Leaf)) 'rejected --run-tics/--frame-out creates no file'

$r = Invoke-DoomPBTimeout -Arguments @('--run-tics', '0001') -TimeoutMs 3000
$tok = Get-TicSummaryTokens $r.Output
Test-Condition ($r.ExitCode -eq 0 -and -not $r.TimedOut) '--run-tics 0001 exits with 0'
Test-Condition ($tok['requested'] -eq '1' -and $tok['executed'] -eq '1' -and
                $tok['leveltime'] -eq '1' -and $tok['picture_time'] -eq '0') 'headless 0001 leading-zero count yields state 1/1/1/0'
Test-Condition ($r.Output -match 'Mode: clock-only' -and
                $r.Output -match 'Windows QueryPerformanceCounter/QueryPerformanceFrequency') 'headless 0001 reports clock-only and real Windows QPC backend'
Test-Condition ($r.Output -notmatch 'WAD file:' -and $r.Output -notmatch 'TITLEPIC') 'headless --run-tics does not open WAD or TITLEPIC'

$timingCounts = @(35, 35, 70, 70)
$timingLabels = @('35-first', '35-repeat', '70-first', '70-repeat')
for ($ti = 0; $ti -lt $timingCounts.Count; $ti++) {
    $count = $timingCounts[$ti]
    $label = $timingLabels[$ti]
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $r = Invoke-DoomPBTimeout -Arguments @('--run-tics', "$count") -TimeoutMs 7000
    $sw.Stop()
    $tok = Get-TicSummaryTokens $r.Output
    Test-Condition ($r.ExitCode -eq 0 -and -not $r.TimedOut) "headless real clock $label exits with 0 without timeout"
    Test-Condition ($tok['mode'] -eq 'clock-only' -and $tok['rate'] -eq '35' -and
                    $tok['requested'] -eq "$count" -and $tok['executed'] -eq "$count" -and
                    $tok['gametic'] -eq "$count" -and $tok['active'] -eq "$count" -and
                    $tok['paused'] -eq '0' -and $tok['leveltime'] -eq "$count" -and
                    $tok['picture_valid'] -eq '1' -and $tok['picture_time'] -eq "$($count - 1)" -and
                    $tok['terminal_unused'] -eq '0' -and $tok['unexecuted'] -eq '0' -and
                    $tok['stop_reason'] -eq 'TICK_LIMIT') "headless real clock $label exact state ${count}/${count}/$($count - 1)"
    $raw = [long]$tok['raw_due']
    $executed = [long]$tok['executed']
    $dropped = [long]$tok['dropped']
    $unused = [long]$tok['terminal_unused']
    $unexecuted = [long]$tok['unexecuted']
    Test-Condition ($raw -eq ($executed + $dropped + $unused + $unexecuted)) "headless real clock $label accounting invariant raw=executed+dropped+unused+unexecuted"
    $freq = [long]$tok['frequency']
    $elapsedUnits = [long]$tok['elapsed_units']
    if ($dropped -eq 0) {
        $minUnits = [long](($count * $freq + 34) / 35)
        Test-Condition ($elapsedUnits -ge $minUnits) "headless real clock $label elapsed >= ceil($count*F/35) with zero drops"
    } else {
        Write-Host "  NOTE: headless $label observed $dropped dropped wall-time tics (host stall); accounting still exact"
        Test-Condition ($elapsedUnits -ge 0 -and $raw -gt 0) "headless real clock $label reported honest drop accounting"
    }
    Test-Condition ([int]$tok['max_batch'] -ge 1 -and [int]$tok['max_batch'] -le 8) "headless real clock $label max batch in 1..8"
    Test-Condition ($sw.ElapsedMilliseconds -lt 6500) "headless real clock $label completed within bounded real time"
}

Write-Host ''
Write-Host '== M5-01 optional real diagnostic window tests =='
if (-not ('W32DoomTic' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class W32DoomTic {
    public delegate bool EnumProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hWndParent, EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr hWnd, out RECT rect);
    public struct RECT { public int Left, Top, Right, Bottom; }
    public static string Text(IntPtr h) { var sb = new StringBuilder(512); GetWindowText(h, sb, 512); return sb.ToString(); }
    public static string ChildTextByPrefix(IntPtr parent, string prefix) {
        string result = "";
        EnumChildWindows(parent, (h, l) => { string t = Text(h); if (t.StartsWith(prefix)) { result = t; return false; } return true; }, IntPtr.Zero);
        return result;
    }
    public static bool ClickButton(IntPtr parent, string label) {
        IntPtr found = IntPtr.Zero;
        EnumChildWindows(parent, (h, l) => { if (Text(h) == label) { found = h; return false; } return true; }, IntPtr.Zero);
        if (found == IntPtr.Zero) return false;
        return PostMessage(found, 0x00F5, IntPtr.Zero, IntPtr.Zero);
    }
    public static bool CloseTop(IntPtr h) { return PostMessage(h, 0x0010, IntPtr.Zero, IntPtr.Zero); }
    public static string ClientSize(IntPtr h) { RECT r; GetClientRect(h, out r); return (r.Right - r.Left) + "x" + (r.Bottom - r.Top); }
}
'@
}
$diagEvidence = Join-Path $repoRoot 'build\m5_01_tic_window_evidence.log'
if (Test-Path -LiteralPath $diagEvidence) { Remove-Item -LiteralPath $diagEvidence -Force }

function Start-DiagWindowProcess {
    param([int]$Count, [string]$Tag)
    $outFile = Join-Path $repoRoot ("build\m5_diag_${Tag}_out.txt")
    $errFile = Join-Path $repoRoot ("build\m5_diag_${Tag}_err.txt")
    if (Test-Path -LiteralPath $outFile) { Remove-Item -LiteralPath $outFile -Force }
    if (Test-Path -LiteralPath $errFile) { Remove-Item -LiteralPath $errFile -Force }
    $p = Start-Process -FilePath $exePath -ArgumentList @('--run-tics', "$Count", '--tic-window') -PassThru -RedirectStandardOutput $outFile -RedirectStandardError $errFile
    $hwnd = [IntPtr]::Zero
    $deadline = (Get-Date).AddSeconds(3)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 25
        $p.Refresh()
        if ($p.HasExited) { break }
        if ($p.MainWindowHandle -ne [IntPtr]::Zero) { $hwnd = $p.MainWindowHandle; break }
    }
    return [pscustomobject]@{ Process = $p; Hwnd = $hwnd; OutFile = $outFile; ErrFile = $errFile; Tag = $Tag }
}

function Get-DiagOuterLevel {
    param([IntPtr]$Hwnd)
    $t = [W32DoomTic]::ChildTextByPrefix($Hwnd, 'Outer tic:')
    if ($t -match 'Outer tic:\s*(\d+)\s+Level time:\s*(\d+)') {
        return @([long]$Matches[1], [long]$Matches[2])
    }
    return @(-1, -1)
}

function Wait-DiagExit {
    param([System.Diagnostics.Process]$Process, [int]$TimeoutMs = 5000)
    if (-not $Process.WaitForExit($TimeoutMs)) {
        try { $Process.Kill() } catch {}
        return $false
    }
    return $true
}

# Case 1: automatic completion at 70 outer tics.
$dw = Start-DiagWindowProcess -Count 70 -Tag 'auto'
Test-Condition ($dw.Hwnd -ne [IntPtr]::Zero) 'M5-01 diagnostic window appeared for --run-tics 70 --tic-window'
if ($dw.Hwnd -ne [IntPtr]::Zero) {
    $title = [W32DoomTic]::Text($dw.Hwnd)
    $client = [W32DoomTic]::ClientSize($dw.Hwnd)
    Test-Condition ($title -eq 'DoomPB 0.4.0 - M5-01 tic loop diagnostic') 'M5-01 diagnostic title exact'
    Test-Condition ($client -eq '480x240') 'M5-01 diagnostic client area 480x240'
    Test-Condition ([W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Outer tic:') -ne '') 'M5-01 diagnostic text counter present'
    $firstText = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Outer tic:')
    $sawChange = $false
    $deadline = (Get-Date).AddSeconds(1.5)
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 40
        $t = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Outer tic:')
        if ($t -ne $firstText -and $t -ne '') { $sawChange = $true; break }
    }
    Test-Condition $sawChange 'M5-01 automatic diagnostic window counters changed while running'
}
$exited = Wait-DiagExit -Process $dw.Process -TimeoutMs 5000
Test-Condition $exited 'M5-01 --run-tics 70 --tic-window auto-closes and exits'
$outText = (Get-Content -LiteralPath $dw.OutFile -Raw -ErrorAction SilentlyContinue)
if ($null -eq $outText) { $outText = '' }
$tok = Get-TicSummaryTokens $outText
Test-Condition ($dw.Process.ExitCode -eq 0) 'M5-01 diagnostic auto-completion exits with 0'
Test-Condition ($tok['requested'] -eq '70' -and $tok['executed'] -eq '70' -and
                $tok['leveltime'] -eq '70' -and $tok['picture_time'] -eq '69' -and
                $tok['stop_reason'] -eq 'TICK_LIMIT' -and [int]$tok['presentation_updates'] -gt 0) 'M5-01 diagnostic auto-completion summary exact 70 tics TICK_LIMIT'
Add-Content -LiteralPath $diagEvidence -Value "AUTO title=[$title] client=[$client] summary=[$($outText -split "`r?`n" | Where-Object { $_ -like 'Summary:*' })]"

# Case 2: pause/resume and manual close before 350 limit.
$dw = Start-DiagWindowProcess -Count 350 -Tag 'pause_resume'
$clickedPause = $false
$clickedResume = $false
$clickedClose = $false
$boolPausedFreeze = $false
$boolResumedAdvance = $false
if ($dw.Hwnd -ne [IntPtr]::Zero) {
    $deadline = (Get-Date).AddSeconds(2)
    $ol = @(0, 0)
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        $ol = Get-DiagOuterLevel $dw.Hwnd
        if ($ol[1] -gt 0 -and $ol[0] -ge 4) { break }
    }
    $clickedPause = [W32DoomTic]::ClickButton($dw.Hwnd, 'Pause')
    $deadline = (Get-Date).AddSeconds(1.5)
    $pauseText = ''
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        $pauseText = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Paused:')
        if ($pauseText -match 'yes') { break }
    }
    $pausedOL = Get-DiagOuterLevel $dw.Hwnd
    $pausedPic = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Picture update:')
    Start-Sleep -Milliseconds 400
    $deadline = (Get-Date).AddSeconds(1.0)
    $pausedOL2 = $pausedOL
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        $pausedOL2 = Get-DiagOuterLevel $dw.Hwnd
        if ($pausedOL2[0] -ge ($pausedOL[0] + 4)) { break }
    }
    $pausedPic2 = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Picture update:')
    $boolPausedFreeze = ($pausedOL2[0] -ge ($pausedOL[0] + 3) -and
                         $pausedOL2[1] -eq $pausedOL[1] -and
                         $pausedPic2 -eq $pausedPic -and $pauseText -match 'yes')
    $clickedResume = [W32DoomTic]::ClickButton($dw.Hwnd, 'Resume')
    $deadline = (Get-Date).AddSeconds(1.5)
    $resumeText = ''
    $resumedOL = @(0, 0)
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        $resumeText = [W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Paused:')
        $resumedOL = Get-DiagOuterLevel $dw.Hwnd
        if ($resumeText -match 'no' -and $resumedOL[1] -gt $pausedOL[1]) { break }
    }
    $boolResumedAdvance = ($resumeText -match 'no' -and $resumedOL[1] -gt $pausedOL[1])
    $clickedClose = [W32DoomTic]::ClickButton($dw.Hwnd, 'Close')
    Add-Content -LiteralPath $diagEvidence -Value ("PAUSE_RESUME paused=[$($pausedOL -join '/')] after=[$($pausedOL2 -join '/')] pic=[$pausedPic] pic2=[$pausedPic2] resumed=[$($resumedOL -join '/')]")
}
$exited = Wait-DiagExit -Process $dw.Process -TimeoutMs 3000
Test-Condition ($dw.Hwnd -ne [IntPtr]::Zero) 'M5-01 350-tic diagnostic window appeared'
Test-Condition $clickedPause 'M5-01 native Pause button click posted'
Test-Condition $boolPausedFreeze 'M5-01 paused outer tics continue while leveltime and picture stay frozen >=3 outer tics'
Test-Condition $clickedResume 'M5-01 native Resume button click posted'
Test-Condition $boolResumedAdvance 'M5-01 resume advances leveltime again'
Test-Condition $clickedClose 'M5-01 native Close button click posted'
Test-Condition $exited 'M5-01 manual Close exits before 350 limit'
$outText = (Get-Content -LiteralPath $dw.OutFile -Raw -ErrorAction SilentlyContinue)
if ($null -eq $outText) { $outText = '' }
$tok = Get-TicSummaryTokens $outText
$executed = [long]$tok['executed']; $paused = [long]$tok['paused']; $active = [long]$tok['active']; $leveltime = [long]$tok['leveltime']
Test-Condition ($dw.Process.ExitCode -eq 0) 'M5-01 USER_QUIT diagnostic exits with 0'
Test-Condition ($tok['stop_reason'] -eq 'USER_QUIT' -and $executed -lt 350 -and $executed -gt 0) 'M5-01 manual close reports USER_QUIT before target'
Test-Condition ($paused -gt 0 -and $active -eq $leveltime -and ($active + $paused) -eq $executed) 'M5-01 pause/resume summary invariants active+paused=executed, active=leveltime'
Test-Condition ($tok['picture_valid'] -eq '1' -and [long]$tok['picture_time'] -eq ($leveltime - 1)) 'M5-01 pause/resume summary picture_time=leveltime-1'
Add-Content -LiteralPath $diagEvidence -Value "PAUSE_RESUME_FINAL summary=[$($outText -split "`r?`n" | Where-Object { $_ -like 'Summary:*' })]"

# Case 3: close during pause without any forced tick.
$dw = Start-DiagWindowProcess -Count 350 -Tag 'close_pause'
$clickedPause = $false
$clickedClose = $false
$pausedOuter = 0
$pausedLevel = 0
if ($dw.Hwnd -ne [IntPtr]::Zero) {
    $deadline = (Get-Date).AddSeconds(2)
    $ol = @(0, 0)
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        $ol = Get-DiagOuterLevel $dw.Hwnd
        if ($ol[1] -gt 0 -and $ol[0] -ge 3) { break }
    }
    $clickedPause = [W32DoomTic]::ClickButton($dw.Hwnd, 'Pause')
    $deadline = (Get-Date).AddSeconds(1.0)
    while ((Get-Date) -lt $deadline -and -not $dw.Process.HasExited) {
        Start-Sleep -Milliseconds 30
        if ([W32DoomTic]::ChildTextByPrefix($dw.Hwnd, 'Paused:') -match 'yes') { break }
    }
    Start-Sleep -Milliseconds 200
    $snap = Get-DiagOuterLevel $dw.Hwnd
    $pausedOuter = $snap[0]
    $pausedLevel = $snap[1]
    $clickedClose = [W32DoomTic]::ClickButton($dw.Hwnd, 'Close')
}
$exited = Wait-DiagExit -Process $dw.Process -TimeoutMs 3000
Test-Condition ($dw.Hwnd -ne [IntPtr]::Zero -and $clickedPause -and $clickedClose) 'M5-01 close-during-pause controls posted'
Test-Condition $exited 'M5-01 close during pause exits promptly'
$outText = (Get-Content -LiteralPath $dw.OutFile -Raw -ErrorAction SilentlyContinue)
if ($null -eq $outText) { $outText = '' }
$tok = Get-TicSummaryTokens $outText
$executed = [long]$tok['executed']; $paused = [long]$tok['paused']; $active = [long]$tok['active']; $leveltime = [long]$tok['leveltime']
Test-Condition ($dw.Process.ExitCode -eq 0 -and $tok['stop_reason'] -eq 'USER_QUIT' -and $executed -lt 350) 'M5-01 close during pause reports USER_QUIT exit 0'
Test-Condition ($paused -gt 0 -and $active -eq $leveltime -and ($active + $paused) -eq $executed -and $leveltime -gt 0) 'M5-01 close during pause keeps active=paused-consistent accounting'
Test-Condition ($executed -le ($pausedOuter + 4)) 'M5-01 close during pause shows no forced catch-up or large tick jump after close'
Test-Condition ([long]$tok['picture_time'] -eq ($leveltime - 1)) 'M5-01 close during pause keeps frozen picture handoff valid'
Add-Content -LiteralPath $diagEvidence -Value "CLOSE_PAUSE paused_snapshot=[$pausedOuter/$pausedLevel] summary=[$($outText -split "`r?`n" | Where-Object { $_ -like 'Summary:*' })]"
Test-Condition (Test-Path -LiteralPath $diagEvidence -PathType Leaf) 'M5-01 diagnostic evidence log written under ignored build/'

Write-Host ''
if ($script:failures -ne 0) {
    Write-Host "$($script:failures) of $($script:checks) checks failed." -ForegroundColor Red
    exit 1
}

Write-Host "All $($script:checks) checks passed." -ForegroundColor Green
exit 0
