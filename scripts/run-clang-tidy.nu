#!/usr/bin/env nu

use config.nu [repositoryRootDir, buildDir]
use visualize-clang-tidy-report.nu [visualizeClangTidyReport]

const clangTidyReportDirName = "clang-tidy-reports"

# Returns true for normal clang-tidy progress/summary lines
def is-progress-line [line: string]: nothing -> bool {
    let clean = ($line | ansi strip | str trim)
    return (
        ($clean | is-empty)
        or ($clean =~ '^\[\d+/\d+\] Processing file ')
        or ($clean =~ '^\d+ warnings?( and \d+ errors?)? generated\.$')
        or ($clean =~ '^Suppressed \d+ warnings?')
        or ($clean =~ '^Use -header-filter=')
    )
}

def main [] {
    const clangTidyConfigPath = path self ../.clang-tidy

    let compileCommands = $buildDir | path join "compile_commands.json" | open
    let filesToAnalyze = $compileCommands | get file
    
    let clangTidyArgs = [
        "--use-color",
        "--config-file", $clangTidyConfigPath,
        "-p", $buildDir,
        ...$filesToAnalyze
    ]

    let timestamp = (date now | format date "%Y-%m-%d_%H-%M-%S%.3f")
    let reportsDir = ($buildDir | path join $clangTidyReportDirName)
    mkdir $reportsDir

    let rawReportPath = ($reportsDir | path join $"report_($timestamp).txt")

    let nonProgressErrors = (
        ^clang-tidy ...$clangTidyArgs
            o> $rawReportPath
            e>| lines | where { |line|
                if (is-progress-line $line) {
                    print $line
                    return false
                } else {
                    return true
                }
            }
    ) | str trim

    let clangTidyExitCode = $env.LAST_EXIT_CODE

    if ($clangTidyExitCode != 0) {
        print -e "Error occurred when running clang-tidy:"
        if ($nonProgressErrors | is-not-empty) {
            print -e $nonProgressErrors
        }
        exit $clangTidyExitCode
    }

    if ($nonProgressErrors | is-not-empty) {
        print -e "Unexpected stderr output from clang-tidy:"
        print -e $nonProgressErrors
    }

    let reportHtml = (open --raw $rawReportPath | visualizeClangTidyReport)
    let htmlReportPath = ($reportsDir | path join $"report_($timestamp).html")
    $reportHtml | save -f $htmlReportPath

    print $"Saved reports to ($reportsDir):"
    print $"  Raw:  ($rawReportPath)"
    print $"  HTML: ($htmlReportPath)"
}
