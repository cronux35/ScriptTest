# 📋 Guide de déploiement pour l'authentification OPC UA avec AppVision

Ce guide explique comment déployer manuellement les certificats générés par le script `Generate-OPCUACerts.ps1` sur un **serveur AppVision OPC UA hors domaine**, en utilisant une **PKI Windows (AD CS)**.

---

## 📌 Prérequis

1. **Un poste du domaine** : Pour exécuter le script `Generate-OPCUACerts.ps1` et générer les certificats.
2. **Une PKI Windows (AD CS)** : Avec les modèles de certificats `OPC UA Server` et `OPC UA Client` configurés.
3. **Un serveur AppVision OPC UA** : Hors domaine, avec accès au dossier `C:\ProgramData\OPC Foundation\pki\`.
4. **Un client OPC UA** : Par exemple, **UaExpert** pour tester la connexion.
5. **Droits d'administration** : Sur le poste du domaine et le serveur AppVision.

---

## 🚀 Étapes de déploiement

### **1️⃣ Exécuter le script de génération des certificats**

Sur un **poste du domaine** (avec accès à la CA) :

1. Ouvrez **PowerShell en tant qu'administrateur**.
2. Exécutez le script `Generate-OPCUACerts.ps1` avec les paramètres adaptés :
   ```powershell
   .\Generate-OPCUACerts.ps1 \
       -CACertName "DOMAINE-DC-CA" \
       -ServerName "AppVisionServer" \
       -Users @("francois", "jeanne") \
       -OutputDir "C:\Temp\OPCUA_Certs" \
       -CertPassword "P@ssw0rd"
   ```
   - **`CACertName`** : Nom de ta CA racine (ex: `DOMAINE-DC-CA`).
   - **`ServerName`** : Nom du serveur AppVision (ex: `AppVisionServer` ou son IP).
   - **`Users`** : Liste des utilisateurs (ex: `@("francois", "jeanne")`).
   - **`OutputDir`** : Dossier où les fichiers seront générés (ex: `C:\Temp\OPCUA_Certs`).
   - **`CertPassword`** : Mot de passe pour les fichiers `.pfx` (par défaut : `P@ssw0rd`).

3. **Vérifie les fichiers générés** dans `C:\Temp\OPCUA_Certs` :
   ```
   OPCUA_Certs/
   ├── CA_Root.der                     # Certificat racine de la CA
   ├── server_cert.pfx                 # Certificat serveur (avec clé privée)
   ├── server_cert.der                 # Certificat serveur (pour AppVision)
   ├── francois_cert.pfx               # Certificat utilisateur (avec clé privée)
   ├── francois_cert.der               # Certificat utilisateur (optionnel)
   ├── jeanne_cert.pfx                 # (si plusieurs utilisateurs)
   ├── jeanne_cert.der
   ├── DEPLOYMENT_REPORT.md            # Rapport de déploiement
   └── ...
   ```

---

### **2️⃣ Copier les fichiers sur le serveur AppVision**

> ⚠️ **À faire manuellement** : Copie les fichiers `.der` depuis le poste du domaine vers le serveur AppVision.

| **Fichier**               | **Chemin source**                          | **Chemin destination sur AppVision**                     | **Obligatoire ?** |
|--------------------------|-------------------------------------------|----------------------------------------------------------|------------------|
| `CA_Root.der`             | `C:\Temp\OPCUA_Certs\CA_Root.der`        | `C:\ProgramData\OPC Foundation\pki\issuer\`            | ✅ Oui           |
| `CA_Root.der`             | `C:\Temp\OPCUA_Certs\CA_Root.der`        | `C:\ProgramData\OPC Foundation\pki\issuerUser\`       | ✅ Oui           |
| `server_cert.der`         | `C:\Temp\OPCUA_Certs\server_cert.der`    | `C:\ProgramData\OPC Foundation\pki\trusted\`          | ✅ Oui           |
| `francois_cert.der`       | `C:\Temp\OPCUA_Certs\francois_cert.der`  | `C:\ProgramData\OPC Foundation\pki\trustedUser\`     | ❌ Non           |

#### **Commandes PowerShell pour copier les fichiers** (exemple) :
```powershell
# Copie depuis un partage réseau (ex: \\POSTE_DU_DOMAINE\C$\Temp\OPCUA_Certs)
Copy-Item -Path "\\POSTE_DU_DOMAINE\C$\Temp\OPCUA_Certs\CA_Root.der" -Destination "C:\ProgramData\OPC Foundation\pki\issuer\" -Force
Copy-Item -Path "\\POSTE_DU_DOMAINE\C$\Temp\OPCUA_Certs\CA_Root.der" -Destination "C:\ProgramData\OPC Foundation\pki\issuerUser\" -Force
Copy-Item -Path "\\POSTE_DU_DOMAINE\C$\Temp\OPCUA_Certs\server_cert.der" -Destination "C:\ProgramData\OPC Foundation\pki\trusted\" -Force
```

---

### **3️⃣ Vérifier les dossiers `pki` sur le serveur AppVision**

Exécute ce script PowerShell **sur le serveur AppVision** pour créer les dossiers si nécessaire :

```powershell
$pkiPaths = @(
    "C:\ProgramData\OPC Foundation\pki\issuer",
    "C:\ProgramData\OPC Foundation\pki\issuerUser",
    "C:\ProgramData\OPC Foundation\pki\trusted",
    "C:\ProgramData\OPC Foundation\pki\trustedUser"
)
foreach ($path in $pkiPaths) {
    if (!(Test-Path $path)) {
        New-Item -ItemType Directory -Path $path -Force
        Write-Host "Dossier créé : $path" -ForegroundColor Green
    }
}
```

---

### **4️⃣ Configurer `Opc.Ua.Server.Config.xml`**

Vérifie que le fichier de configuration du serveur AppVision (`Opc.Ua.Server.Config.xml`) contient les sections suivantes :

#### **1. Activer l'authentification par certificat** :
```xml
<UserTokenPolicies>
    <!-- Désactive l'authentification anonyme si nécessaire -->
    <!-- <ua:UserTokenPolicy>
        <ua:TokenType>Anonymous_0</ua:TokenType>
        <ua:SecurityPolicyUri>http://opcfoundation.org/UA/SecurityPolicy#None</ua:SecurityPolicyUri>
    </ua:UserTokenPolicy> -->
    
    <!-- Active l'authentification par certificat -->
    <ua:UserTokenPolicy>
        <ua:TokenType>Certificate_2</ua:TokenType>
        <ua:SecurityPolicyUri>http://opcfoundation.org/UA/SecurityPolicy#Basic256Sha256</ua:SecurityPolicyUri>
    </ua:UserTokenPolicy>
</UserTokenPolicies>
```

#### **2. Configurer les chemins des certificats** :
```xml
<TrustedUserCertificates>
    <StoreType>Directory</StoreType>
    <StorePath>%CommonApplicationData%\OPC Foundation\pki\trustedUser\</StorePath>
</TrustedUserCertificates>
<UserIssuerCertificates>
    <StoreType>Directory</StoreType>
    <StorePath>%CommonApplicationData%\OPC Foundation\pki\issuerUser\</StorePath>
</UserIssuerCertificates>
```

> 💡 **Chemin complet** : `%CommonApplicationData%` = `C:\ProgramData`.

---

### **5️⃣ Redémarrer le service AppVision OPC UA**

Après avoir copié les fichiers et vérifié la configuration, **redémarre le service** pour appliquer les changements :

```powershell
# Arrête le service (remplace par le nom exact du service AppVision)
Stop-Service -Name "AppVisionOPCUAServer" -Force

# Attend 5 secondes
Start-Sleep -Seconds 5

# Démarre le service
Start-Service -Name "AppVisionOPCUAServer"
```

> ⚠️ **Note** : Le nom du service peut varier. Utilise `Get-Service` pour le trouver.

---

## 🖥 Configuration du client (UaExpert)

### **1️⃣ Importer le certificat racine (`CA_Root.der`)**

1. Ouvre **UaExpert**.
2. Va dans **`Security → Trusted Certificates`**.
3. Clique sur **`Import`** et sélectionne le fichier `CA_Root.der` (depuis `C:\Temp\OPCUA_Certs\`).

---

### **2️⃣ Importer le certificat utilisateur (`{user}_cert.pfx`)**

1. Dans UaExpert, va dans **`Security → User Certificates`**.
2. Clique sur **`Import`** et sélectionne le fichier `{user}_cert.pfx` (ex: `francois_cert.pfx`).
3. **Mot de passe** : Saisis le mot de passe utilisé pour générer les certificats (par défaut : `P@ssw0rd`).

---

### **3️⃣ Configurer la connexion au serveur**

1. Clique sur **`+`** pour ajouter une nouvelle connexion.
2. **URL du serveur** :
   ```
   opc.tcp://[IP_DU_SERVEUR]:51211/UA/OpcUAServer
   ```
   *(Remplace `[IP_DU_SERVEUR]` par l’IP de ton serveur AppVision.)*

3. **Paramètres de sécurité** :
   - **Security Policy** : `Basic256Sha256`
   - **Security Mode** : `SignAndEncrypt` (recommandé) ou `Sign`.

4. **Authentification** :
   - **User Identity** : Sélectionne le certificat utilisateur importé (ex: `francois`).

5. **Valide la connexion** :
   - Si tout est correct, UaExpert devrait se connecter **sans erreur** et afficher les variables AppVision.

---

## ⚠️ Résolution des problèmes

| **Problème** | **Cause** | **Solution** |
|--------------|-----------|--------------|
| **Erreur "The certificate is not trusted"** | Le certificat racine n’est pas importé dans UaExpert. | Vérifie que `CA_Root.der` est bien dans **Trusted Certificates** dans UaExpert. |
| **Erreur "No valid user token"** | Le serveur n’accepte pas les certificats utilisateurs. | Vérifie que `<UserTokenPolicy>` pour `Certificate_2` est activé dans `Opc.Ua.Server.Config.xml`. |
| **Erreur "Connection failed: BadSecurityChecksFailed"** | Le certificat utilisateur n’est pas valide (expiré, mauvais format). | Vérifie la date de validité et le format (`.pfx` pour UaExpert, `.der` pour le serveur). |
| **UaExpert ne voit pas les variables** | Le service AppVision n’a pas redémarré. | Redémarre le service AppVision OPC UA. |
| **Erreur "Access denied" lors de la copie des fichiers** | Permissions insuffisantes sur `C:\ProgramData\OPC Foundation\pki\`. | Donne les droits **Lecture/Écriture** au compte du service AppVision sur ces dossiers. |

---

## 🔐 Bonnes pratiques de sécurité

1. **Protège les fichiers `.pfx`** :
   - Ils contiennent des **clés privées**. Conserve-les dans un endroit sécurisé (ex: coffre-fort numérique).
   - Utilise un **mot de passe fort** pour les `.pfx`.

2. **Limite les droits d’accès** :
   - Seuls les **administrateurs** et le **compte du service AppVision** doivent avoir accès à `C:\ProgramData\OPC Foundation\pki\`.

3. **Surveille les dates d’expiration** :
   - Les certificats ont une durée de vie limitée (par défaut : 1 an). Planifie leur **renouvellement** avant expiration.

4. **Sauvegarde les certificats** :
   - Sauvegarde les fichiers `.pfx` et `.der` dans un **emplacement sécurisé** (ex: disque dur chiffré, NAS sécurisé).

---

## 📌 Exemple de structure finale sur le serveur AppVision

```
C:\ProgramData\OPC Foundation\pki\
├── issuer\
│   └── CA_Root.der          # Certificat racine de la CA
├── issuerUser\
│   └── CA_Root.der          # Même certificat racine
├── trusted\
│   └── server_cert.der      # Certificat du serveur
└── trustedUser\
    ├── francois_cert.der    # Certificat utilisateur (optionnel)
    └── jeanne_cert.der      # (si plusieurs utilisateurs)
```

---

## 📚 Ressources supplémentaires

- [Documentation OPC UA Security](https://opcfoundation.org/UA/Security/)
- [Guide AD CS (Microsoft Docs)](https://docs.microsoft.com/fr-fr/windows-server/identity/ad-cs/active-directory-certificate-services-overview)
- [UaExpert Documentation](https://www.unified-automation.com/products/uaexpert.html)

---

## 💬 Support

Si tu rencontres des problèmes :
1. Vérifie les **logs du serveur AppVision** (ex: `Event Viewer` sur Windows).
2. Utilise **`certutil -view`** pour inspecter les certificats.
3. Contacte le support **AppVision** ou ton administrateur **AD CS**.
