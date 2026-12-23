# Build OneApps on Windows x64

Install stable Rust with the MSVC toolchain, Visual Studio Build Tools with **Desktop development with C++**, and the Windows SDK. Use PowerShell from the project root. The GitHub repository contains the app, UI, native code, tests, and packaging scripts.

## Compile from source

```powershell
git clone https://github.com/Azrinfreeman/OneApps.git
Set-Location OneApps
cargo check --locked --all-targets
.\sestavit.ps1
```

The build produces `OneApps.exe`. Compilation works without the optional runtime files. Some tools, tests, and the installer need the files listed in [tools.sha256](../tools.sha256).

## Restore runtime files

Until an `Azrinfreeman/OneApps` release is published, you can restore the verified runtime tools from the [upstream QUANT 1.20.0 release](https://github.com/noqter/QUANT/releases/tag/v1.20.0). Exit the app from the tray before starting your local build. The following command reads the installed tools from `%LOCALAPPDATA%\Programs\OneApps\tools` (falling back to `%LOCALAPPDATA%\Programs\QUANT\tools`) and copies them into the checkout after verifying their SHA-256 hashes.

```powershell
.\restore-tools.ps1 -Installed
```

If you already have the matching portable package, you can instead run `.\restore-tools.ps1 -Archive .\OneApps-1.20.0-Windows-x64.zip`. GitHub's automatic source ZIP contains source files only. A hash mismatch stops the restore without overwriting an existing tool.

## Verify the build

```powershell
.\sestavit.ps1 -Test
.\tools\node.exe --test ui\mcp.test.cjs ui\phone.test.cjs
$check = Start-Process .\OneApps.exe -ArgumentList '--check-package' -Wait -PassThru -WindowStyle Hidden
if ($check.ExitCode -ne 0) { throw 'OneApps package check failed' }
```

The package check validates the bundled tools without starting capture or changing preferences. The regular tests skip cases that require special hardware or live services.

## Create packages

For the portable ZIP, install the x64 MSVC redistributable files in Visual Studio Build Tools. For the MSI and bootstrapper, also install WiX Toolset 4.0.6 and its matching Bal extension.

```powershell
wix extension add WixToolset.Bal.wixext/4.0.6
.\portable.ps1
.\installer\build.ps1 -Archive .\dist\OneApps-1.20.0-Windows-x64.zip
```

Follow the [security checklist](../SECURITY.md) before sharing changes. Use `sestavit.ps1` for release builds so Rust remaps local paths. If the packaging check detects a profile path in OneApps.exe, review the build flags and rebuild.

Use a fresh output directory for each build. The MSI installs per user. Keep both installer files together for offline use. The web installer and updater point to `Azrinfreeman/OneApps` releases. Replace the upstream public verification key in `ui/update.cjs` with your own Ed25519 public key before publishing signed updates. Local builds and tests require no signing credentials.
