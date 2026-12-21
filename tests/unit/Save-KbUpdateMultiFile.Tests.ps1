BeforeAll {
    $repositoryRoot = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    Import-Module (Join-Path $repositoryRoot 'kbupdate.psd1') -Force -ErrorAction Stop
}

Describe 'Save-KbUpdate multi-file Catalog downloads' {
    InModuleScope kbupdate {
        It 'downloads every file in one Catalog update to its own destination' {
            $updateId = '518e8c19-88b2-4f35-b0b0-84fe4cb0cd16'
            $title = '2026-12 Cumulative Update for .NET Framework 3.5, 4.8 and 4.8.1 for Microsoft server operating system version 21H2 for x64 (KB5139776)'
            $firstFileName = 'windows10.0-kb5137287-x64-ndp48_f158b8233dc919e1e05eee762672afcd5d8b2904.msu'
            $secondFileName = 'windows10.0-kb5137284-x64-ndp481_5c0042077c156198fe75e13ab56d5e8fdb854723.msu'
            $firstUri = "https://catalog.s.download.windowsupdate.com/c/msdownload/update/software/secu/2026/12/$firstFileName"
            $secondUri = "https://catalog.s.download.windowsupdate.com/c/msdownload/update/software/secu/2026/12/$secondFileName"

            # Minimal HTML shapes returned by the two Catalog requests.
            $searchResponse = [pscustomobject]@{
                Content     = '<html><body>Catalog search results</body></html>'
                InputFields = @(
                    [pscustomobject]@{
                        Type  = 'Button'
                        Value = 'Download'
                        Class = ''
                        ID    = $updateId
                    }
                )
                Links       = @(
                    [pscustomobject]@{
                        ID        = "${updateId}_link"
                        OuterHTML = "<a id=`"${updateId}_link`">$title</a>"
                    }
                )
            }
            $downloadDialog = @"
var downloadInformation = new Array();
downloadInformation[0] = new Object();
downloadInformation[0].updateID = '$updateId';
downloadInformation[0].isHotFix = false;
downloadInformation[0].enTitle = '$title';
downloadInformation[0].sizeLanguage = '';
downloadInformation[0].files = new Array();
downloadInformation[0].files[0] = new Object();
downloadInformation[0].files[0].url = '$firstUri';
downloadInformation[0].files[0].digest = '8Vi4Iz3JGeHgXu52JnKvzV2LKQQ=';
downloadInformation[0].files[0].fileName = '$firstFileName';
downloadInformation[0].files[1] = new Object();
downloadInformation[0].files[1].url = '$secondUri';
downloadInformation[0].files[1].digest = 'XABCB3wVYZj+deE6tW1ej9uFRyM=';
downloadInformation[0].files[1].fileName = '$secondFileName';
"@

            Mock Invoke-KbCatalogRequest -ParameterFilter {
                $Uri.AbsolutePath -eq '/Search.aspx'
            } {
                $searchResponse
            }
            Mock Invoke-KbCatalogRequest -ParameterFilter {
                $Uri.AbsolutePath -eq '/DownloadDialog.aspx'
            } {
                [pscustomobject]@{ Content = $downloadDialog }
            }

            $targetDirectory = Join-Path $TestDrive 'KB5139776'
            $null = New-Item -ItemType Directory -Path $targetDirectory -Force

            # Store the requested URI in each file so a combined destination is detectable.
            Mock Invoke-TlsWebRequest {
                [IO.File]::WriteAllText($OutFile, $Uri.AbsoluteUri)
                [pscustomobject]@{ Content = '' }
            }

            $output = @(
                Save-KbUpdate -Pattern 'KB5139776' -Path $targetDirectory -Source Web -UseWebRequest -Confirm:$false
            )

            $files = @(Get-ChildItem -LiteralPath $targetDirectory -File)
            $files.Count | Should -Be 2
            $files.Name | Should -Contain $firstFileName
            $files.Name | Should -Contain $secondFileName
            $output.Count | Should -Be 2

            [IO.File]::ReadAllText((Join-Path $targetDirectory $firstFileName)) |
                Should -Be $firstUri
            [IO.File]::ReadAllText((Join-Path $targetDirectory $secondFileName)) |
                Should -Be $secondUri

            Should -Invoke Invoke-KbCatalogRequest -Times 1 -Exactly -ParameterFilter {
                $Uri.AbsolutePath -eq '/Search.aspx' -and $Uri.Query -match 'KB5139776'
            }
            Should -Invoke Invoke-KbCatalogRequest -Times 1 -Exactly -ParameterFilter {
                $Uri.AbsolutePath -eq '/DownloadDialog.aspx'
            }
            Should -Invoke Invoke-TlsWebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri.AbsoluteUri -eq $firstUri -and $OutFile -eq (Join-Path $targetDirectory $firstFileName)
            }
            Should -Invoke Invoke-TlsWebRequest -Times 1 -Exactly -ParameterFilter {
                $Uri.AbsoluteUri -eq $secondUri -and $OutFile -eq (Join-Path $targetDirectory $secondFileName)
            }
        }
    }
}
