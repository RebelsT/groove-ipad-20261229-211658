# Builds this source as an unsigned IPA using your own GitHub account.
# No Spotify secret, password, signing certificate or paid service is required by this script.
$ErrorActionPreference = "Stop"
Set-Location -LiteralPath $PSScriptRoot
function Run-Native {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe exited with code $LASTEXITCODE." }
}

foreach ($command in @("git", "gh")) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) { throw "$command is not installed. Install Git and GitHub CLI first." }
}
if (-not (Test-Path -LiteralPath "Groove.xcodeproj\project.pbxproj")) { throw "Please extract the full ZIP before building." }

Write-Host "Checking your GitHub login..." -ForegroundColor Cyan
& gh auth status
if ($LASTEXITCODE -ne 0) { throw "Sign in with: gh auth login --web. Then run this script again." }
$owner = (& gh api user --jq .login).Trim()
if ($LASTEXITCODE -ne 0 -or -not $owner) { throw "Could not verify GitHub account." }
if (-not (Test-Path -LiteralPath ".git")) {
    Run-Native "git" @("init", "-b", "main")
    # Use GitHub's privacy-friendly commit email for this repository only.
    $accountId = (& gh api user --jq .id).Trim()
    if ($LASTEXITCODE -ne 0) { throw "Could not fetch your GitHub user ID." }
    Run-Native "git" @("config", "user.name", $owner)
    Run-Native "git" @("config", "user.email", "$accountId+$owner@users.noreply.github.com")
}
$remote = ""
if ((& git remote) -contains "origin") { $remote = (& git remote get-url origin).Trim() }
if (-not $remote) {
    Write-Host ""
    Write-Host "PUBLIC: GitHub's standard macOS runners are free; anyone can view this app's source." -ForegroundColor Yellow
    Write-Host "The source contains no Spotify credentials. Enter your Client ID only inside the installed app."
    $confirm = Read-Host "Type PUBLIC to approve creating a public GitHub repository; anything else cancels"
    if ($confirm -cne "PUBLIC") { Write-Host "Cancelled before publishing."; exit 0 }
    Run-Native "git" @("add", "--", ".")
    $changes = & git status --porcelain
    if ($changes) { Run-Native "git" @("commit", "-m", "Build original Groove iPad app") }
    $repo = "groove-ipad-" + (Get-Date -Format "yyyyMMdd-HHmmss")
    Run-Native "gh" @("repo", "create", "$owner/$repo", "--public", "--source", ".", "--remote", "origin", "--push")
} else {
    Write-Host "Existing remote: $remote"
    $confirm = Read-Host "Type PUSH to publish updates to this repository; anything else cancels"
    if ($confirm -cne "PUSH") { Write-Host "Cancelled."; exit 0 }
    Run-Native "git" @("add", "--", ".")
    if (& git status --porcelain) { Run-Native "git" @("commit", "-m", "Update Groove iPad app") }
    Run-Native "git" @("push", "-u", "origin", "main")
}

$repository = (& gh repo view --json nameWithOwner --jq .nameWithOwner).Trim()
if ($LASTEXITCODE -ne 0 -or -not $repository) { throw "Could not locate the new GitHub repository." }
$sha = (& git rev-parse HEAD).Trim()
Write-Host "Repository: https://github.com/$repository" -ForegroundColor Cyan
Write-Host "Waiting for the GitHub Actions build to start..."
$runId = ""
for ($attempt = 0; $attempt -lt 24; $attempt++) {
    $runId = & gh run list --repo $repository --commit $sha --limit 1 --json databaseId --jq '.[0].databaseId // empty'
    if ($LASTEXITCODE -eq 0 -and $runId) { break }
    Start-Sleep -Seconds 5
}
if (-not $runId) {
    Write-Host "No build was found yet. See https://github.com/$repository/actions and run the Build iPad IPA workflow manually." -ForegroundColor Yellow
    exit 1
}
$runId = $runId.Trim()
Write-Host "Build: https://github.com/$repository/actions/runs/$runId" -ForegroundColor Cyan
& gh run watch $runId --repo $repository --exit-status
if ($LASTEXITCODE -ne 0) { throw "The build failed. Open the Actions link above to see the build log." }

$output = Join-Path $PSScriptRoot "Output"
New-Item -ItemType Directory -Force -Path $output | Out-Null
Run-Native "gh" @("run", "download", $runId, "--repo", $repository, "--name", "Groove-iPad", "--dir", $output)
$ipa = Join-Path $output "Groove.ipa"
if (-not (Test-Path -LiteralPath $ipa)) { throw "The expected IPA was not found in Output." }
Write-Host ""
Write-Host "READY: $ipa" -ForegroundColor Green
Write-Host "Open Sideloadly, connect your iPad, select Groove.ipa, and sign with your Apple ID."
Invoke-Item -LiteralPath $output
