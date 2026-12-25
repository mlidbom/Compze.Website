# HTTP reads that are repeated on server errors and missing responses, which pass. From Compze's release scripts, where they failed
# releases before.

function InvokeHttpRead {
    # Invoke-WebRequest reads $Uri with the supplied parameters. It makes up to five attempts, retrying on a server
    # error (5xx), a connection failure, a disconnect before the response, or a timeout (-TimeoutSec).
    # A warning precedes each retry. After the last attempt the caller receives the response with
    # -SkipHttpErrorCheck, or the error.
    param([uri]$Uri)
    for ($attempt = 1; ; $attempt++) {
        $pause = [Math]::Min(5 * $attempt, 15)
        try {
            $response = Invoke-WebRequest -Uri $Uri @args
            if ($attempt -ge 5 -or [int]$response.StatusCode -lt 500) { return $response }
            Write-Warning "$Uri responded with $($response.StatusCode): retrying in $pause s."
        } catch [System.Net.Http.HttpRequestException] {
            # Without -SkipHttpErrorCheck, an unsuccessful response throws HttpResponseException, an HttpRequestException
            # with the response. Any other HttpRequestException came with no response.
            $answer = if ($_.Exception -is [Microsoft.PowerShell.Commands.HttpResponseException]) { [int]$_.Exception.Response.StatusCode }
            if ($attempt -ge 5 -or ($answer -and $answer -lt 500)) { throw }
            $what = if ($answer) { "responded with $answer" } else { "returned no response ($($_.Exception.GetBaseException().Message.TrimEnd('.')))" }
            Write-Warning "$Uri ${what}: retrying in $pause s."
        } catch [System.Threading.Tasks.TaskCanceledException] {
            # .NET cancels a read whose timeout elapsed with a TimeoutException inside. Any other cancellation is the caller's at
            # once. Ctrl+C never gets here: it stops the pipeline, for which PowerShell runs no catch block.
            if ($attempt -ge 5 -or $_.Exception.InnerException -isnot [TimeoutException]) { throw }
            Write-Warning "$Uri timed out ($($_.Exception.Message.TrimEnd('.'))): retrying in $pause s."
        }
        Start-Sleep -Seconds $pause
    }
}
