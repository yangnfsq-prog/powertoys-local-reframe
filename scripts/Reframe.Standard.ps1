. (Join-Path $PSScriptRoot 'Reframe.Common.ps1')
. (Join-Path $PSScriptRoot 'Reframe.Web.ps1')

function Get-ReframeKnowledgeBase {
    $path = Join-Path (Get-ReframeRepoRoot) 'knowledge\terms.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Knowledge base not found: $path"
    }
    return (Read-ReframeJson -Path $path)
}

function Get-ReframeContextLabels {
    $path = Join-Path (Get-ReframeRepoRoot) 'config\standard-context.zh-CN.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Standard context labels not found: $path"
    }
    return (Read-ReframeJson -Path $path)
}

function Get-ReframeKnowledgeMatches {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [int]$Limit = 4
    )

    $knowledge = Get-ReframeKnowledgeBase
    $query = $Text.ToLowerInvariant()
    $ranked = New-Object System.Collections.Generic.List[object]
    $index = 0

    foreach ($entry in @($knowledge.entries)) {
        $score = 0
        $matchedKeywords = New-Object System.Collections.Generic.List[string]
        $term = ([string]$entry.term).ToLowerInvariant()
        if ($term -and $query.Contains($term)) {
            $score += 5
            $matchedKeywords.Add([string]$entry.term)
        }

        foreach ($keyword in @($entry.keywords)) {
            $needle = ([string]$keyword).ToLowerInvariant()
            if ($needle -and $query.Contains($needle)) {
                $score += 1 + [Math]::Min(4, [Math]::Floor($needle.Length / 4))
                if (-not $matchedKeywords.Contains([string]$keyword)) {
                    $matchedKeywords.Add([string]$keyword)
                }
            }
        }

        if ($score -gt 0) {
            $ranked.Add([pscustomobject]@{
                Index = $index
                Score = $score
                MatchedKeywords = @($matchedKeywords.ToArray())
                Entry = $entry
            })
        }
        $index++
    }

    return @($ranked |
        Sort-Object @{ Expression = { $_.Score }; Descending = $true }, @{ Expression = { $_.Index }; Ascending = $true } |
        Select-Object -First $Limit)
}

function ConvertTo-ReframeKnowledgeContext {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$KnowledgeMatches,
        $Labels
    )

    if (-not $Labels) {
        $Labels = Get-ReframeContextLabels
    }
    if ($KnowledgeMatches.Count -eq 0) {
        return [string]$Labels.noMatch
    }

    $sections = New-Object System.Collections.Generic.List[string]
    $number = 1
    foreach ($hit in $KnowledgeMatches) {
        $entry = $hit.Entry
        $lines = @(
            ([string]$Labels.entryHeader -f $number),
            ("{0}: {1}" -f $Labels.term, $entry.term),
            ("{0}: {1}" -f $Labels.domain, $entry.domain),
            ("{0}: {1}" -f $Labels.plain, $entry.plain),
            ("{0}: {1}" -f $Labels.example, $entry.example),
            ("{0}: {1}" -f $Labels.sourceTitle, $entry.sourceTitle),
            ("{0}: {1}" -f $Labels.sourceUrl, $entry.sourceUrl),
            ("{0}: {1}" -f $Labels.verifiedAt, $entry.verifiedAt),
            ("{0}: {1}" -f $Labels.ask, $entry.ask)
        )
        $sections.Add(($lines -join "`n"))
        $number++
    }
    return ($sections -join "`n`n")
}

function Test-ReframeStandardOutput {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Output,
        [Parameter(Mandatory = $true)][string]$InputText,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$KnowledgeMatches,
        [Parameter(Mandatory = $true)]$Labels
    )

    $issues = New-Object System.Collections.Generic.List[string]
    if (-not $Output.Contains([string]$Labels.termsMarker)) {
        $issues.Add('missing required terms section')
    }
    if (-not $Output.Contains([string]$Labels.rewriteMarker)) {
        $issues.Add('missing required rewritten requirement section')
    }
    else {
        $rewriteText = $Output.Substring($Output.IndexOf([string]$Labels.rewriteMarker))
        $rewriteBody = $rewriteText.Substring(([string]$Labels.rewriteMarker).Length).Trim()
        $rewriteCompact = $rewriteBody -replace '\s', ''
        $maxRewriteChars = [int]$Labels.maxRewriteChars
        if ($rewriteCompact.Length -gt $maxRewriteChars) {
            $issues.Add(("rewritten requirement is too long ({0} characters); compress it to at most {1}" -f $rewriteCompact.Length, $maxRewriteChars))
        }
    }

    if ($KnowledgeMatches.Count -gt 0) {
        $requiredUrls = [Math]::Min(3, $KnowledgeMatches.Count)
        $citedUrls = 0
        $scrubbed = $Output
        foreach ($hit in $KnowledgeMatches) {
            $url = [string]$hit.Entry.sourceUrl
            if ($Output.Contains($url)) {
                $citedUrls++
            }
            else {
                $shortTerm = ([string]$hit.Entry.term -split [regex]::Escape([string]$Labels.termPrefixDelimiter))[0]
                if ($shortTerm -and $Output.Contains($shortTerm)) {
                    $issues.Add(("mentions local term '{0}' without its original source URL" -f $shortTerm))
                }
            }
            $scrubbed = $scrubbed.Replace($url, '')
        }
        if ($citedUrls -lt $requiredUrls) {
            $issues.Add(("only {0} of the minimum {1} required local source URLs were cited" -f $citedUrls, $requiredUrls))
        }
        if ([regex]::IsMatch($scrubbed, 'https?://')) {
            $issues.Add('contains a URL that was not supplied by a retrieved local entry')
        }
    }
    else {
        $hasMissNotice = $false
        foreach ($marker in @($Labels.noMatchMarkers)) {
            if ($Output.Contains([string]$marker)) {
                $hasMissNotice = $true
                break
            }
        }
        if (-not $hasMissNotice) {
            $issues.Add('must explicitly state that the local knowledge base had no matching entry')
        }
        if ([regex]::IsMatch($Output, 'https?://')) {
            $issues.Add('contains an external URL even though no local entry was retrieved')
        }
    }

    return [pscustomobject]@{
        Valid = ($issues.Count -eq 0)
        Issues = @($issues.ToArray())
    }
}

function Get-ReframeStandardResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$InputText,
        [string]$Model,
        [string]$Endpoint,
        [int]$MatchLimit = 5,
        [int]$TimeoutSeconds = 180,
        [switch]$OnlineFallback,
        [string]$SearchQuery
    )

    if ([string]::IsNullOrWhiteSpace($InputText)) {
        throw 'Input text is empty.'
    }
    if ($InputText.Length -gt 2500) {
        throw ("Input is too long for this prototype ({0} characters). Limit: 2500 characters." -f $InputText.Length)
    }

    $meta = Get-ReframeMetadata
    if (-not $Model) {
        $Model = [string]$meta.model
    }
    if (-not $Endpoint) {
        $Endpoint = [string]$meta.endpoint
    }
    $Endpoint = $Endpoint.TrimEnd('/')

    $labels = Get-ReframeContextLabels
    $retrieved = @(Get-ReframeKnowledgeMatches -Text $InputText -Limit $MatchLimit)
    if ($retrieved.Count -eq 0) {
        if ($OnlineFallback) {
            return (Get-ReframeWebFallbackResult -InputText $InputText -SearchQuery $SearchQuery -Model $Model -Endpoint $Endpoint -TimeoutSeconds $TimeoutSeconds)
        }
        $fallbackPath = Join-Path (Get-ReframeRepoRoot) 'prompts\standard-nomatch.zh-CN.md'
        $fallback = [IO.File]::ReadAllText($fallbackPath, [Text.Encoding]::UTF8).TrimEnd()
        return [pscustomobject]@{
            Output = $fallback
            Mode = 'none'
            Model = $Model
            ElapsedSeconds = 0.0
            ModelTotalSeconds = 0.0
            PromptTokens = 0
            OutputTokens = 0
            Attempts = 0
            RetrievedTerms = @()
            Hits = @()
            MatchLimit = $MatchLimit
            SearchQuery = ''
            SearchResultsCount = 0
            WebSources = @()
        }
    }

    $systemPath = Join-Path (Get-ReframeRepoRoot) 'prompts\standard-system.zh-CN.txt'
    $systemPrompt = [IO.File]::ReadAllText($systemPath, [Text.Encoding]::UTF8).TrimEnd()
    if (-not $systemPrompt) {
        throw "Standard prompt is empty or missing: $systemPath"
    }

    $knowledgeText = ConvertTo-ReframeKnowledgeContext -KnowledgeMatches $retrieved -Labels $labels
    $userMessage = @(
        [string]$labels.knowledgeHeader,
        $knowledgeText,
        '',
        [string]$labels.userHeader,
        [string]$labels.userStart,
        $InputText,
        [string]$labels.userEnd
    ) -join "`n"

    $watch = [Diagnostics.Stopwatch]::StartNew()
    $messages = New-Object System.Collections.Generic.List[object]
    $messages.Add(@{ role = 'system'; content = $systemPrompt })
    $messages.Add(@{ role = 'user'; content = $userMessage })

    $response = $null
    $output = ''
    $attempts = 0
    $validation = $null
    for ($attempt = 0; $attempt -lt 2; $attempt++) {
        $attempts = $attempt + 1
        $temperature = 0.2
        if ($attempt -gt 0) {
            $temperature = 0.0
        }
        $payload = @{
            model = $Model
            stream = $false
            think = $false
            keep_alive = '10m'
            messages = @($messages.ToArray())
            options = @{
                temperature = $temperature
                top_p = 0.85
                num_predict = 1700
                num_ctx = 8192
            }
        } | ConvertTo-Json -Depth 12 -Compress
        $body = [Text.Encoding]::UTF8.GetBytes($payload)
        $response = Invoke-RestMethod -Uri ($Endpoint + '/api/chat') -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec $TimeoutSeconds
        $output = [string]$response.message.content
        if ([string]::IsNullOrWhiteSpace($output)) {
            throw 'The model returned an empty response.'
        }
        $validation = Test-ReframeStandardOutput -Output $output -InputText $InputText -KnowledgeMatches $retrieved -Labels $labels
        if ($validation.Valid) {
            break
        }
        if ($attempt -eq 0) {
            $messages.Add(@{ role = 'assistant'; content = $output })
            $repair = ([string]$labels.repairPrefix) + (@($validation.Issues) -join '; ') + ([string]$labels.repairSuffix)
            $messages.Add(@{ role = 'user'; content = $repair })
        }
    }
    $watch.Stop()

    if (-not $validation.Valid) {
        throw ("Report failed local grounding checks after {0} attempt(s): {1}" -f $attempts, (@($validation.Issues) -join '; '))
    }

    $terms = @($retrieved | ForEach-Object { [string]$_.Entry.term })
    $hits = @()
    foreach ($hit in $retrieved) {
        $hits += [pscustomobject]@{
            id = [string]$hit.Entry.id
            term = [string]$hit.Entry.term
            score = [int]$hit.Score
            matchedKeywords = @($hit.MatchedKeywords)
            sourceUrl = [string]$hit.Entry.sourceUrl
        }
    }

    $totalFromModel = 0.0
    if ($null -ne $response.total_duration) {
        $totalFromModel = [Math]::Round(([double]$response.total_duration / 1000000000.0), 2)
    }

    return [pscustomobject]@{
        Output = $output
        Mode = 'local'
        Model = $Model
        ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds, 2)
        ModelTotalSeconds = $totalFromModel
        PromptTokens = [int]$response.prompt_eval_count
        OutputTokens = [int]$response.eval_count
        Attempts = $attempts
        RetrievedTerms = @($terms)
        Hits = @($hits)
        MatchLimit = $MatchLimit
        SearchQuery = ''
        SearchResultsCount = 0
        WebSources = @()
    }
}
