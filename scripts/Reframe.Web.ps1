function Get-ReframeWebConfig {
    $path = Join-Path (Get-ReframeRepoRoot) 'config\standard-web.zh-CN.json'
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Web config not found: $path"
    }
    return (Read-ReframeJson -Path $path)
}

function Get-ReframeWebSearchQuery {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$InputText,
        [string]$Model,
        [string]$Endpoint
    )

    $meta = Get-ReframeMetadata
    if (-not $Model) {
        $Model = [string]$meta.model
    }
    if (-not $Endpoint) {
        $Endpoint = [string]$meta.endpoint
    }
    $Endpoint = $Endpoint.TrimEnd('/')
    $webConfig = Get-ReframeWebConfig
    $promptPath = Join-Path (Get-ReframeRepoRoot) ([string]$webConfig.queryPromptFile)
    $prompt = [IO.File]::ReadAllText($promptPath, [Text.Encoding]::UTF8).TrimEnd()

    $payload = @{
        model = $Model
        stream = $false
        think = $false
        keep_alive = '10m'
        messages = @(
            @{ role = 'system'; content = $prompt },
            @{ role = 'user'; content = $InputText }
        )
        options = @{
            temperature = 0.1
            num_predict = 48
            num_ctx = 2048
        }
    } | ConvertTo-Json -Depth 12 -Compress
    $body = [Text.Encoding]::UTF8.GetBytes($payload)
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $response = Invoke-RestMethod -Uri ($Endpoint + '/api/chat') -Method Post -ContentType 'application/json; charset=utf-8' -Body $body -TimeoutSec 60
    $watch.Stop()

    $query = [string]$response.message.content
    $query = ($query -replace "`r?`n+", ' ').Trim()
    $query = $query.Trim([char[]]@('"', "'", '`'))
    $query = ($query -replace '\s+', ' ').Trim()
    if (-not $query -or $query.Length -gt 80) {
        throw 'The local model did not produce a usable search query.'
    }

    return [pscustomobject]@{
        Query = $query
        PromptTokens = [int]$response.prompt_eval_count
        OutputTokens = [int]$response.eval_count
        ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds, 2)
    }
}

function Test-ReframePublicHttpUrl {
    param([string]$Url)
    try {
        $uri = [Uri]$Url
    }
    catch {
        return $false
    }
    if ($uri.Scheme -notin @('http', 'https')) {
        return $false
    }
    $hostName = $uri.Host.ToLowerInvariant()
    if (-not $hostName -or $hostName -eq 'localhost' -or $hostName.EndsWith('.local') -or $hostName.EndsWith('.internal')) {
        return $false
    }

    $address = $null
    if ([Net.IPAddress]::TryParse($hostName, [ref]$address)) {
        if ([Net.IPAddress]::IsLoopback($address)) {
            return $false
        }
        $bytes = $address.GetAddressBytes()
        if ($address.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetwork) {
            if ($bytes[0] -eq 10 -or $bytes[0] -eq 127 -or
                ($bytes[0] -eq 169 -and $bytes[1] -eq 254) -or
                ($bytes[0] -eq 192 -and $bytes[1] -eq 168) -or
                ($bytes[0] -eq 172 -and $bytes[1] -ge 16 -and $bytes[1] -le 31)) {
                return $false
            }
        }
        elseif ($address.AddressFamily -eq [Net.Sockets.AddressFamily]::InterNetworkV6) {
            if ($address.IsIPv6LinkLocal -or $address.IsIPv6SiteLocal) {
                return $false
            }
            if (($bytes[0] -band 0xFE) -eq 0xFC) {
                return $false
            }
        }
    }
    return $true
}

function Get-ReframeBingSearchResults {
    param(
        [Parameter(Mandatory = $true)][string]$Query,
        [Parameter(Mandatory = $true)]$Config
    )

    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $searchUrl = ([string]$Config.searchUrlTemplate).Replace('{0}', [Uri]::EscapeDataString($Query))
    try {
        $response = Invoke-WebRequest -Uri $searchUrl -UseBasicParsing -TimeoutSec ([int]$Config.searchTimeoutSeconds) -Headers @{
            'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) ReframeLocalPrototype/0.4'
        } -ErrorAction Stop
        [xml]$document = [string]$response.Content
        $results = New-Object System.Collections.Generic.List[object]
        foreach ($item in @($document.rss.channel.item) | Select-Object -First ([int]$Config.maxResults)) {
            $title = [Net.WebUtility]::HtmlDecode(([string]$item.title).Trim())
            $link = ([string]$item.link).Trim()
            if (-not $link -or -not (Test-ReframePublicHttpUrl -Url $link)) {
                continue
            }
            if ($results.Count -ge [int]$Config.maxResults) {
                break
            }
            $results.Add([pscustomobject]@{
                Title = $title
                Url = $link
                Snippet = [Net.WebUtility]::HtmlDecode(([string]$item.description).Trim())
            })
        }
        return @($results.ToArray())
    }
    catch {
        return @()
    }
}

function Get-ReframeQueryTokens {
    param(
        [string]$Query,
        [AllowEmptyCollection()][object[]]$StopWords = @()
    )
    $tokens = New-Object System.Collections.Generic.List[string]
    $lower = $Query.ToLowerInvariant()
    foreach ($match in [regex]::Matches($lower, '[a-z0-9]+|[\u4e00-\u9fff]+')) {
        $chunk = $match.Value
        if ($chunk -match '^[a-z0-9]+$') {
            if ($chunk.Length -ge 2 -and $StopWords -notcontains $chunk -and -not $tokens.Contains($chunk)) {
                $tokens.Add($chunk)
            }
        }
        elseif ($chunk.Length -le 4) {
            if ($StopWords -notcontains $chunk -and -not $tokens.Contains($chunk)) {
                $tokens.Add($chunk)
            }
        }
        else {
            for ($index = 0; $index -lt ($chunk.Length - 1); $index++) {
                $bigram = $chunk.Substring($index, 2)
                if ($StopWords -notcontains $bigram -and -not $tokens.Contains($bigram)) {
                    $tokens.Add($bigram)
                }
            }
        }
    }
    return @($tokens.ToArray())
}

function Get-ReframeWebPageExcerpts {
    param(
        [Parameter(Mandatory = $true)]$SearchResult,
        [Parameter(Mandatory = $true)][string]$Query,
        [Parameter(Mandatory = $true)]$Config
    )

    if (-not (Test-ReframePublicHttpUrl -Url ([string]$SearchResult.Url))) {
        return $null
    }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    try {
        $response = Invoke-WebRequest -Uri ([string]$SearchResult.Url) -UseBasicParsing -TimeoutSec ([int]$Config.pageTimeoutSeconds) -MaximumRedirection 5 -Headers @{
            'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/126 Safari/537.36'
            'Accept-Language' = 'zh-CN,zh;q=0.9,en;q=0.6'
        } -ErrorAction Stop
        $finalUri = [string]$response.BaseResponse.ResponseUri.AbsoluteUri
        if (-not (Test-ReframePublicHttpUrl -Url $finalUri)) {
            return $null
        }
        $html = [string]$response.Content
    }
    catch {
        return $null
    }
    if (-not $html) {
        return $null
    }
    if ($html.Length -gt [int]$Config.maxPageBytes) {
        $html = $html.Substring(0, [int]$Config.maxPageBytes)
    }

    $title = [string]$SearchResult.Title
    if ($html -match '(?is)<title[^>]*>(.*?)</title>') {
        $parsedTitle = [Net.WebUtility]::HtmlDecode(([regex]::Replace($matches[1], '<[^>]+>', ' ') -replace '\s+', ' ').Trim())
        if ($parsedTitle) {
            $title = $parsedTitle
        }
    }

    $clean = [regex]::Replace($html, '(?is)<script.*?</script>|<style.*?</style>|<noscript.*?</noscript>|<svg.*?</svg>|<nav.*?</nav>|<footer.*?</footer>', ' ')
    $tokens = @(Get-ReframeQueryTokens -Query $Query -StopWords @($Config.stopWords))
    $scored = New-Object System.Collections.Generic.List[object]
    $seen = New-Object System.Collections.Generic.HashSet[string]
    foreach ($match in [regex]::Matches($clean, '(?is)<p[^>]*>(.*?)</p>')) {
        $text = [Net.WebUtility]::HtmlDecode(([regex]::Replace($match.Groups[1].Value, '<[^>]+>', ' ') -replace '\s+', ' ').Trim())
        if ($text.Length -lt 25 -or -not $seen.Add($text)) {
            continue
        }
        $lowerText = $text.ToLowerInvariant()
        $score = 0
        foreach ($token in $tokens) {
            if ($lowerText.Contains([string]$token)) {
                $score++
            }
        }
        if ($score -le 0) {
            continue
        }
        $maxChars = [int]$Config.maxExcerptChars
        if ($text.Length -gt $maxChars) {
            $text = $text.Substring(0, $maxChars) + '...'
        }
        $scored.Add([pscustomobject]@{ Text = $text; Score = $score; Length = $text.Length })
    }
    if ($scored.Count -eq 0) {
        return $null
    }

    $selected = @($scored | Sort-Object @{ Expression = { $_.Score }; Descending = $true }, @{ Expression = { $_.Length }; Descending = $true } | Select-Object -First ([int]$Config.maxExcerptsPerPage))
    $pageScore = 0
    foreach ($item in $selected) {
        $pageScore += [int]$item.Score
    }
    return [pscustomobject]@{
        Title = $title
        Url = $finalUri
        FetchedAt = (Get-Date -Format 'yyyy-MM-dd')
        Excerpts = @($selected | ForEach-Object { [string]$_.Text })
        Score = $pageScore
    }
}

function Test-ReframeWebOutput {
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Output,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][object[]]$WebSources,
        [Parameter(Mandatory = $true)]$Config,
        [Parameter(Mandatory = $true)]$ContextLabels
    )
    $issues = New-Object System.Collections.Generic.List[string]
    if (-not $Output.Contains([string]$ContextLabels.termsMarker)) {
        $issues.Add('missing required terms section')
    }
    if (-not $Output.Contains([string]$ContextLabels.rewriteMarker)) {
        $issues.Add('missing required rewritten requirement section')
    }
    else {
        $marker = [string]$ContextLabels.rewriteMarker
        $rewriteBody = $Output.Substring($Output.IndexOf($marker)).Substring($marker.Length).Trim()
        $compact = $rewriteBody -replace '\s', ''
        if ($compact.Length -gt [int]$Config.maxRewriteChars) {
            $issues.Add(("rewritten requirement is too long ({0} characters)" -f $compact.Length))
        }
    }

    $allowed = @($WebSources | ForEach-Object { [string]$_.Url })
    $cited = 0
    $scrubbed = $Output
    foreach ($url in $allowed) {
        if ($Output.Contains($url)) {
            $cited++
        }
        $scrubbed = $scrubbed.Replace($url, '')
    }
    if ($cited -lt 1 -and $allowed.Count -gt 0) {
        $issues.Add('no fetched source URL was cited')
    }
    if ([regex]::IsMatch($scrubbed, 'https?://')) {
        $issues.Add('contains a URL outside the fetched web sources')
    }

    return [pscustomobject]@{
        Valid = ($issues.Count -eq 0)
        Issues = @($issues.ToArray())
    }
}

function Get-ReframeWebFallbackResult {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$InputText,
        [string]$SearchQuery,
        [string]$Model,
        [string]$Endpoint,
        [int]$TimeoutSeconds = 180
    )

    $meta = Get-ReframeMetadata
    if (-not $Model) {
        $Model = [string]$meta.model
    }
    if (-not $Endpoint) {
        $Endpoint = [string]$meta.endpoint
    }
    $Endpoint = $Endpoint.TrimEnd('/')
    $webConfig = Get-ReframeWebConfig
    $labels = $webConfig.labels
    $contextLabels = Get-ReframeContextLabels
    $repoRoot = Get-ReframeRepoRoot
    $watch = [Diagnostics.Stopwatch]::StartNew()

    $queryPromptTokens = 0
    $queryOutputTokens = 0
    if (-not $SearchQuery) {
        $queryResult = Get-ReframeWebSearchQuery -InputText $InputText -Model $Model -Endpoint $Endpoint
        $SearchQuery = [string]$queryResult.Query
        $queryPromptTokens = [int]$queryResult.PromptTokens
        $queryOutputTokens = [int]$queryResult.OutputTokens
    }

    $searchResults = @(Get-ReframeBingSearchResults -Query $SearchQuery -Config $webConfig)
    $pages = New-Object System.Collections.Generic.List[object]
    foreach ($result in @($searchResults | Select-Object -First ([int]$webConfig.maxPagesToFetch))) {
        $page = Get-ReframeWebPageExcerpts -SearchResult $result -Query $SearchQuery -Config $webConfig
        if ($null -ne $page) {
            $pages.Add($page)
        }
    }

    if ($pages.Count -eq 0) {
        $template = [IO.File]::ReadAllText((Join-Path $repoRoot ([string]$webConfig.unavailableFile)), [Text.Encoding]::UTF8).TrimEnd()
        $output = $template.Replace('{QUERY}', $SearchQuery).Replace('{PROVIDER}', [string]$webConfig.providerName)
        $watch.Stop()
        return [pscustomobject]@{
            Output = $output
            Mode = 'web-unavailable'
            Model = $Model
            ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds, 2)
            ModelTotalSeconds = 0.0
            PromptTokens = 0
            OutputTokens = 0
            QueryPromptTokens = $queryPromptTokens
            QueryOutputTokens = $queryOutputTokens
            Attempts = 0
            RetrievedTerms = @()
            Hits = @()
            MatchLimit = 0
            SearchQuery = $SearchQuery
            SearchResultsCount = $searchResults.Count
            WebSources = @()
        }
    }

    $contextSections = New-Object System.Collections.Generic.List[string]
    $number = 1
    foreach ($page in $pages) {
        $lines = @(
            ([string]$labels.entryHeader -f $number),
            ("{0}: {1}" -f $labels.title, $page.Title),
            ("{0}: {1}" -f $labels.url, $page.Url),
            ("{0}: {1}" -f $labels.fetchedAt, $page.FetchedAt),
            ("{0}:" -f $labels.excerpt)
        )
        foreach ($excerpt in @($page.Excerpts)) {
            $lines += ("- " + [string]$excerpt)
        }
        $contextSections.Add(($lines -join "`n"))
        $number++
    }
    $userMessage = @(
        ([string]$labels.webPromptPrefix),
        '',
        ([string]$labels.contextHeader),
        ("{0}: {1}" -f $labels.searchQuery, $SearchQuery),
        '',
        ($contextSections -join "`n`n"),
        '',
        ([string]$contextLabels.userHeader),
        ([string]$contextLabels.userStart),
        $InputText,
        ([string]$contextLabels.userEnd)
    ) -join "`n"

    $systemPath = Join-Path $repoRoot ([string]$webConfig.webPromptFile)
    $systemPrompt = [IO.File]::ReadAllText($systemPath, [Text.Encoding]::UTF8).TrimEnd()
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
        $validation = Test-ReframeWebOutput -Output $output -WebSources @($pages.ToArray()) -Config $webConfig -ContextLabels $contextLabels
        if ($validation.Valid) {
            break
        }
        if ($attempt -eq 0) {
            $messages.Add(@{ role = 'assistant'; content = $output })
            $repair = ([string]$webConfig.repairPrefix) + (@($validation.Issues) -join '; ') + ([string]$webConfig.repairSuffix)
            $messages.Add(@{ role = 'user'; content = $repair })
        }
    }
    $watch.Stop()
    if (-not $validation.Valid) {
        throw ("Web report failed local checks after {0} attempt(s): {1}" -f $attempts, (@($validation.Issues) -join '; '))
    }

    $webSources = @($pages | ForEach-Object {
        [pscustomobject]@{
            title = [string]$_.Title
            url = [string]$_.Url
            fetchedAt = [string]$_.FetchedAt
        }
    })
    $totalFromModel = 0.0
    if ($null -ne $response.total_duration) {
        $totalFromModel = [Math]::Round(([double]$response.total_duration / 1000000000.0), 2)
    }
    return [pscustomobject]@{
        Output = $output
        Mode = 'web'
        Model = $Model
        ElapsedSeconds = [Math]::Round($watch.Elapsed.TotalSeconds, 2)
        ModelTotalSeconds = $totalFromModel
        PromptTokens = [int]$response.prompt_eval_count
        OutputTokens = [int]$response.eval_count
        QueryPromptTokens = $queryPromptTokens
        QueryOutputTokens = $queryOutputTokens
        Attempts = $attempts
        RetrievedTerms = @()
        Hits = @()
        MatchLimit = 0
        SearchQuery = $SearchQuery
        SearchResultsCount = $searchResults.Count
        WebSources = @($webSources)
    }
}
