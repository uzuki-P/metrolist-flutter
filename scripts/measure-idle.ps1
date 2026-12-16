# Supply only the verified process IDs for the client, launcher and its engine.
param([Parameter(Mandatory)][int[]]$Ids, [int]$Seconds=15)
$ErrorActionPreference='Stop'
$start=Get-Process -Id $Ids
$cpu=($start|Measure-Object CPU -Sum).Sum
$watch=[Diagnostics.Stopwatch]::StartNew()
Start-Sleep -Seconds $Seconds
$end=Get-Process -Id $Ids
$elapsed=$watch.Elapsed.TotalSeconds
$end | Select-Object Id,Name,WorkingSet64,PrivateMemorySize64 | ConvertTo-Csv -NoTypeInformation
"Seconds=$elapsed"
"CPU_percent_of_one_core=$(100*(($end|Measure-Object CPU -Sum).Sum-$cpu)/$elapsed)"
