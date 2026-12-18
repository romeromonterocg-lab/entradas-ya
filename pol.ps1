$ClusterName  = "entradasya"
$Region       = "us-east-1"
$ProfileName  = "PROFILE_NAME"
$PrincipalArn = "arn:aws:iam::ACCOUNT_ID:role/entradasya-github-deploy"
$PolicyName   = "AmazonEKSEditPolicy"
$PolicyArn    = "arn:aws:eks::aws:cluster-access-policy/$PolicyName"
$AccessScope  = "type=namespace,namespaces=entradasya"

Write-Host "=== BEFORE: Associated access policies ===" -ForegroundColor Cyan
aws eks list-associated-access-policies `
  --cluster-name $ClusterName `
  --region $Region `
  --principal-arn $PrincipalArn `
  --profile $ProfileName `
  --output table

Write-Host "`nAssociating $PolicyName ($AccessScope)..." -ForegroundColor Yellow
aws eks associate-access-policy `
  --cluster-name $ClusterName `
  --region $Region `
  --principal-arn $PrincipalArn `
  --policy-arn $PolicyArn `
  --access-scope $AccessScope `
  --profile $ProfileName

if ($LASTEXITCODE -ne 0) {
  Write-Host "Association failed (exit code $LASTEXITCODE)." -ForegroundColor Red
  exit $LASTEXITCODE
}

Write-Host "`n=== AFTER: Associated access policies ===" -ForegroundColor Green
$afterJson = aws eks list-associated-access-policies `
  --cluster-name $ClusterName `
  --region $Region `
  --principal-arn $PrincipalArn `
  --profile $ProfileName `
  --output json | ConvertFrom-Json

$afterJson.associatedAccessPolicies | Format-Table -AutoSize

$matched = $afterJson.associatedAccessPolicies | Where-Object { $_.policyArn -eq $PolicyArn }
if ($matched) {
  Write-Host "Confirmed: $PolicyName is now bound to $PrincipalArn." -ForegroundColor Green
} else {
  Write-Host "Warning: $PolicyName was not found in the post-check output." -ForegroundColor Red
}