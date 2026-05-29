<#
.SYNOPSIS
    Génère les certificats nécessaires pour un serveur OPC UA AppVision (hors domaine) utilisant une PKI Windows.
    Exporte les fichiers .der et .pfx dans un dossier de sortie pour déploiement manuel.

.DESCRIPTION
    Ce script :
    1. Exporte le certificat racine de la CA en .der.
    2. Génère un certificat pour le serveur AppVision (hors domaine).
    3. Génère des certificats pour les utilisateurs spécifiés.
    4. Exporte tous les fichiers dans un dossier pour déploiement manuel sur le serveur AppVision.

.PARAMETER CACertName
    Nom de la CA racine (ex: "DOMAINE-DC-CA").

.PARAMETER ServerName
    Nom du serveur AppVision (ex: "AppVisionServer" ou son IP).

.PARAMETER Users
    Liste des utilisateurs pour lesquels générer des certificats (ex: @("francois", "jeanne")).

.PARAMETER OutputDir
    Dossier de sortie pour les fichiers générés (ex: "C:\Temp\OPCUA_Certs").

.PARAMETER CertPassword
    Mot de passe pour les fichiers .pfx (par défaut : "P@ssw0rd").

.EXAMPLE
    .\Generate-OPCUACerts.ps1 -CACertName "DOMAINE-DC-CA" -ServerName "AppVisionServer" -Users @("francois", "jeanne") -OutputDir "C:\Temp\OPCUA_Certs"
#>

param (
    [string]$CACertName = "DOMAINE-DC-CA",          # Nom de la CA racine
    [string]$ServerName = "AppVisionServer",       # Nom du serveur AppVision
    [string[]]$Users = @("francois"),              # Liste des utilisateurs
    [string]$OutputDir = "C:\Temp\OPCUA_Certs",     # Dossier de sortie
    [string]$CertPassword = "P@ssw0rd"             # Mot de passe pour les .pfx
)

# --- Vérifications initiales ---
if (-not (Test-Path $OutputDir)) {
    New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
    Write-Host "Dossier de sortie créé : $OutputDir" -ForegroundColor Green
}

# Vérifie que le module PKI est disponible
if (-not (Get-Module -ListAvailable -Name PKI)) {
    Write-Error "Le module PKI n'est pas disponible. Exécutez ce script sur un poste avec AD CS."
    exit 1
}

# --- Étape 1 : Exporter le certificat racine de la CA en .der ---
Write-Host "`n[1/4] Export du certificat racine de la CA..." -ForegroundColor Cyan
try {
    $caCert = Get-ChildItem -Path Cert:\LocalMachine\Root | Where-Object { $_.Subject -like "*$CACertName*" }
    if (-not $caCert) {
        Write-Error "Certificat racine '$CACertName' introuvable dans le magasin Root."
        exit 1
    }
    $caCert | Export-Certificate -FilePath "$OutputDir\CA_Root.der" -Type CERT
    Write-Host "✅ Certificat racine exporté : $OutputDir\CA_Root.der" -ForegroundColor Green
}
catch {
    Write-Error "Échec de l'export du certificat racine : $_"
    exit 1
}

# --- Étape 2 : Générer un certificat pour le serveur AppVision ---
Write-Host "`n[2/4] Génération du certificat pour le serveur AppVision..." -ForegroundColor Cyan
try {
    # Crée une demande de certificat pour le serveur
    $serverReq = @"
[Version]
Signature = `"$Windows NT$`"

[NewRequest]
Subject = `"CN=$ServerName`"
MachineKeySet = TRUE
Exportable = TRUE
KeyLength = 2048
KeyAlgorithm = RSA
HashAlgorithm = SHA256
RequestType = PKCS10
"@
    $serverReq | Out-File -FilePath "$OutputDir\server_req.inf" -Encoding ASCII

    # Génère la demande
    certreq -new "$OutputDir\server_req.inf" "$OutputDir\server_req.req" | Out-Null

    # Soumet la demande à la CA (nécessite d'être sur un poste du domaine)
    Write-Host "   → Soumission de la demande à la CA..."
    certreq -submit -attrib "CertificateTemplate:OPC UA Server" "$OutputDir\server_req.req" "$OutputDir\server_cert.cer" | Out-Null

    # Accepte le certificat
    certreq -accept "$OutputDir\server_cert.cer" | Out-Null

    # Exporte en .pfx (avec clé privée)
    $serverCert = Get-ChildItem -Path Cert:\LocalMachine\My | Where-Object { $_.Subject -like "*$ServerName*" }
    if (-not $serverCert) {
        Write-Error "Certificat serveur introuvable après acceptation."
        exit 1
    }
    $securePassword = ConvertTo-SecureString -String $CertPassword -Force -AsPlainText
    Export-PfxCertificate -Cert $serverCert -FilePath "$OutputDir\server_cert.pfx" -Password $securePassword
    Write-Host "✅ Certificat serveur généré : $OutputDir\server_cert.pfx" -ForegroundColor Green

    # Convertit en .der (pour le serveur AppVision)
    $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2("$OutputDir\server_cert.pfx", $securePassword, [System.Security.Cryptography.X509Certificates.X509KeyStorageFlags]::Exportable)
    [byte[]]$derBytes = $cert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert)
    [IO.File]::WriteAllBytes("$OutputDir\server_cert.der", $derBytes)
    Write-Host "✅ Certificat serveur exporté en .der : $OutputDir\server_cert.der" -ForegroundColor Green
}
catch {
    Write-Error "Échec de la génération du certificat serveur : $_"
    exit 1
}

# --- Étape 3 : Générer des certificats pour chaque utilisateur ---
Write-Host "`n[3/4] Génération des certificats utilisateurs..." -ForegroundColor Cyan
foreach ($user in $Users) {
    try {
        Write-Host "   → Traitement de l'utilisateur : $user"

        # Crée une demande pour l'utilisateur
        $userReq = @"
[Version]
Signature = `"$Windows NT$`"

[NewRequest]
Subject = `"CN=$user`"
Exportable = TRUE
KeyLength = 2048
KeyAlgorithm = RSA
HashAlgorithm = SHA256
RequestType = PKCS10
"@
        $userReq | Out-File -FilePath "$OutputDir\${user}_req.inf" -Encoding ASCII

        # Génère la demande
        certreq -new "$OutputDir\${user}_req.inf" "$OutputDir\${user}_req.req" | Out-Null

        # Soumet la demande à la CA
        certreq -submit -attrib "CertificateTemplate:OPC UA Client" "$OutputDir\${user}_req.req" "$OutputDir\${user}_cert.cer" | Out-Null

        # Accepte le certificat
        certreq -accept "$OutputDir\${user}_cert.cer" | Out-Null

        # Exporte en .pfx (avec clé privée)
        $userCert = Get-ChildItem -Path Cert:\CurrentUser\My | Where-Object { $_.Subject -like "*$user*" }
        if (-not $userCert) {
            Write-Error "Certificat utilisateur '$user' introuvable après acceptation."
            exit 1
        }
        Export-PfxCertificate -Cert $userCert -FilePath "$OutputDir\${user}_cert.pfx" -Password $securePassword
        Write-Host "   ✅ Certificat utilisateur généré : $OutputDir\${user}_cert.pfx" -ForegroundColor Green

        # Convertit en .der (optionnel pour le serveur AppVision)
        $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2("$OutputDir\${user}_cert.pfx", $securePassword)
        [byte[]]$derBytes = $cert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Cert)
        [IO.File]::WriteAllBytes("$OutputDir\${user}_cert.der", $derBytes)
        Write-Host "   ✅ Certificat utilisateur exporté en .der : $OutputDir\${user}_cert.der" -ForegroundColor Green
    }
    catch {
        Write-Error "Échec de la génération du certificat pour $user : $_"
    }
}

# --- Étape 4 : Générer un rapport de déploiement ---
Write-Host "`n[4/4] Génération du rapport de déploiement..." -ForegroundColor Cyan

# Initialise le rapport
$report = @"
# 📋 Rapport de déploiement pour AppVision OPC UA (hors domaine)
**Date** : $(Get-Date -Format "dd/MM/yyyy HH:mm")

## 📁 Fichiers générés (à copier manuellement sur le serveur AppVision)

| Fichier | Chemin source | Chemin destination sur le serveur AppVision | Obligatoire ? |
|---------|---------------|---------------------------------------------|---------------|
| CA_Root.der | $OutputDir\CA_Root.der | C:\ProgramData\OPC Foundation\pki\issuer\ | ✅ Oui |
| CA_Root.der | $OutputDir\CA_Root.der | C:\ProgramData\OPC Foundation\pki\issuerUser\ | ✅ Oui |
| server_cert.der | $OutputDir\server_cert.der | C:\ProgramData\OPC Foundation\pki\trusted\ | ✅ Oui |
"@

# Ajoute les utilisateurs au rapport
foreach ($user in $Users) {
    $report += "| ${user}_cert.der | $OutputDir\${user}_cert.der | C:\ProgramData\OPC Foundation\pki\trustedUser\ | ❌ Non (optionnel) |`n"
}

# Ajoute la configuration requise
$report += @"

## 🔧 Configuration requise sur le serveur AppVision

### 1. Vérifier que les dossiers `pki` existent
Exécutez ce script PowerShell sur le serveur AppVision pour créer les dossiers si nécessaire :

```powershell
\$pkiPaths = @(
    "C:\ProgramData\OPC Foundation\pki\issuer",
    "C:\ProgramData\OPC Foundation\pki\issuerUser",
    "C:\ProgramData\OPC Foundation\pki\trusted",
    "C:\ProgramData\OPC Foundation\pki\trustedUser"
)
foreach (\$path in \$pkiPaths) {
    if (!(Test-Path \$path)) {
        New-Item -ItemType Directory -Path \$path -Force
    }
}
```

### 2. Vérifier `Opc.Ua.Server.Config.xml`
Assurez-vous que les sections suivantes sont présentes dans le fichier de configuration du serveur :

```xml
<UserTokenPolicies>
    <ua:UserTokenPolicy>
        <ua:TokenType>Certificate_2</ua:TokenType>
        <ua:SecurityPolicyUri>http://opcfoundation.org/UA/SecurityPolicy#Basic256Sha256</ua:SecurityPolicyUri>
    </ua:UserTokenPolicy>
</UserTokenPolicies>
<TrustedUserCertificates>
    <StoreType>Directory</StoreType>
    <StorePath>%CommonApplicationData%\OPC Foundation\pki\trustedUser\</StorePath>
</TrustedUserCertificates>
<UserIssuerCertificates>
    <StoreType>Directory</StoreType>
    <StorePath>%CommonApplicationData%\OPC Foundation\pki\issuerUser\</StorePath>
</UserIssuerCertificates>
```

### 3. Redémarrer le service AppVision OPC UA
Après avoir copié les fichiers, redémarrez le service AppVision OPC UA pour appliquer les changements.

## 🖥 Configuration du client (UaExpert)

### 1. Importer le certificat racine (`CA_Root.der`)
- Dans UaExpert : `Security → Trusted Certificates → Import`.
- Sélectionnez le fichier `CA_Root.der`.

### 2. Importer le certificat utilisateur (`{user}_cert.pfx`)
- Dans UaExpert : `Security → User Certificates → Import`.
- Sélectionnez le fichier `{user}_cert.pfx`.
- Mot de passe : `$CertPassword`.

### 3. Configurer la connexion
- **URL** : `opc.tcp://[IP_DU_SERVEUR]:51211/UA/OpcUAServer`
- **Security Policy** : `Basic256Sha256`
- **Security Mode** : `SignAndEncrypt`
- **User Identity** : Sélectionnez le certificat utilisateur importé.

## ⚠️ Notes importantes
- Les fichiers `.pfx` contiennent des **clés privées** : à conserver en sécurité.
- Le mot de passe pour les `.pfx` est : **`$CertPassword`**.
- Si le serveur AppVision ne fait pas confiance aux certificats utilisateurs, vérifiez que :
  - `CA_Root.der` est bien dans `issuerUser\`.
  - Les certificats utilisateurs sont dans `trustedUser\`.

"@

# Sauvegarde le rapport
$report | Out-File -FilePath "$OutputDir\DEPLOYMENT_REPORT.md" -Encoding UTF8
Write-Host "✅ Rapport de déploiement généré : $OutputDir\DEPLOYMENT_REPORT.md" -ForegroundColor Green

# --- Résumé ---
Write-Host "`n🎉 Script terminé avec succès !" -ForegroundColor Green
Write-Host "📁 Tous les fichiers sont disponibles dans : $OutputDir" -ForegroundColor Yellow
Write-Host "📄 Consultez le rapport de déploiement : $OutputDir\DEPLOYMENT_REPORT.md" -ForegroundColor Yellow
