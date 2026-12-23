param([Parameter(Mandatory)][string]$Archive, [string]$Wix='wix')
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=(Resolve-Path -LiteralPath $Archive).Path
$out=Join-Path (Split-Path $zip) 'OneApps-Setup.msi'
if(Test-Path $out){throw 'Use an empty output directory.'}
$temp=Join-Path ([IO.Path]::GetTempPath()) ("oneapps-msi-"+[guid]::NewGuid())
[IO.Compression.ZipFile]::ExtractToDirectory($zip,$temp)
$root=Join-Path $temp 'OneApps'
$version=(Get-Item "$root\OneApps.exe").VersionInfo.ProductVersion
function Get-Components([string]$directory){
    foreach($file in (Get-ChildItem -LiteralPath $directory -File)){
        $name=[Security.SecurityElement]::Escape($file.Name)
        $source=[Security.SecurityElement]::Escape($file.FullName)
        "<Component><File Source=""$source"" Name=""$name"" /></Component>"
    }
}
$xml=@"
<Wix xmlns="http://wixtoolset.org/schemas/v4/wxs">
  <Package Name="OneApps" Manufacturer="OneApps" Version="$version" UpgradeCode="BC8806A4-2311-4C28-9607-332C3B873EC4" Scope="perUser">
    <MajorUpgrade DowngradeErrorMessage="A newer version of OneApps is already installed." />
    <MediaTemplate EmbedCab="yes" CompressionLevel="medium" />
    <StandardDirectory Id="LocalAppDataFolder">
      <Directory Id="Programs" Name="Programs">
        <Directory Id="INSTALLDIR" Name="OneApps">
          $(Get-Components $root)
          <Directory Id="TOOLS" Name="tools">
            $(Get-Components "$root\tools")
          </Directory>
        </Directory>
      </Directory>
    </StandardDirectory>
    <StandardDirectory Id="ProgramMenuFolder">
      <Component Id="StartLink" Guid="FA8C77FE-A7AB-4D9B-A639-EC7823D022E9">
        <Shortcut Id="OneAppsLink" Name="OneApps" Target="[INSTALLDIR]OneApps.exe" WorkingDirectory="INSTALLDIR" />
        <RegistryValue Root="HKCU" Key="Software\OneApps" Name="StartMenu" Type="integer" Value="1" KeyPath="yes"/>
      </Component>
    </StandardDirectory>
    <CustomAction Id="LaunchOneApps" Directory="INSTALLDIR" ExeCommand="&quot;[INSTALLDIR]OneApps.exe&quot; --updated" Execute="immediate" Return="asyncNoWait" />
    <InstallExecuteSequence>
      <Custom Action="LaunchOneApps" After="InstallFinalize" Condition="NOT (REMOVE~=&quot;ALL&quot;) AND NOT ONEAPPS_NOLAUNCH" />
    </InstallExecuteSequence>
    <Feature Id="Main"></Feature>
  </Package>
</Wix>
"@
[xml]$doc=$xml
$ns=$doc.DocumentElement.NamespaceURI
$group=$doc.GetElementsByTagName('Feature')[0]
foreach($component in $doc.GetElementsByTagName('Component')){
    if(!$component.GetAttribute('Id')){$component.SetAttribute('Id','File_'+($component.File.Name -replace '[^a-zA-Z0-9_]','_'))}
    if($component.GetAttribute('Id') -ne 'StartLink'){
        $reg=$doc.CreateElement('RegistryValue',$ns)
        $reg.SetAttribute('Root','HKCU')
        $reg.SetAttribute('Key','Software\OneApps\Files')
        $reg.SetAttribute('Name',$component.GetAttribute('Id'))
        $reg.SetAttribute('Type','integer')
        $reg.SetAttribute('Value','1')
        $reg.SetAttribute('KeyPath','yes')
        [void]$component.AppendChild($reg)
        $component.SetAttribute('Guid',([guid]::new([System.Security.Cryptography.MD5]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes('OneApps/'+$component.GetAttribute('Id'))))).ToString())
    }
    $ref=$doc.CreateElement('ComponentRef',$ns)
    $ref.SetAttribute('Id',$component.GetAttribute('Id'))
    [void]$group.AppendChild($ref)
}

$doc.Save("$temp\Setup.wxs")
& $Wix build "$temp\Setup.wxs" -arch x64 -o $out -pdbtype none -intermediateFolder "$temp\obj"
if($LASTEXITCODE){throw 'MSI build failed'}
Get-FileHash $out
# Small web installer. Burn verifies the MSI against the hash embedded at build time.
$setup=Join-Path (Split-Path $zip) 'OneApps-Setup.exe'
$icon=Join-Path (Split-Path $PSScriptRoot) 'icon.ico'
& $Wix build "$PSScriptRoot\Bundle.wxs" -arch x64 -ext WixToolset.Bal.wixext -d "Version=$version" -d "Msi=$out" -d "Icon=$icon" -out $setup -pdbtype none -intermediateFolder "$temp\bundle"
if($LASTEXITCODE){throw 'Web installer build failed'}
Get-FileHash $setup
