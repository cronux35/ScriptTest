# 🔐 OPC UA Authentication with AppVision

Ce dossier contient les outils et la documentation pour configurer **l'authentification par certificat** sur un **serveur OPC UA AppVision** utilisant une **PKI Windows (AD CS)**.

---

## 📌 Contenu du dossier

| Fichier | Description |
|---------|-------------|
| [`Generate-OPCUACerts.ps1`](Generate-OPCUACerts.ps1) | Script PowerShell pour générer les certificats nécessaires (CA racine, serveur, utilisateurs). |
| [`DEPLOYMENT_GUIDE.md`](DEPLOYMENT_GUIDE.md) | Guide détaillé pour déployer manuellement les certificats sur le serveur AppVision. |
| [`Opc.Ua.Server.Config.example.xml`](Opc.Ua.Server.Config.example.xml) | Exemple de fichier de configuration pour activer l'authentification par certificat. |

---

## 🚀 Utilisation

### **1. Générer les certificats**

Exécute le script `Generate-OPCUACerts.ps1` sur un **poste du domaine** (avec accès à la PKI Windows) :

```powershell
.\[Generate-OPCUACerts.ps1](Generate-OPCUACerts.ps1) \
    -CACertName "DOMAINE-DC-CA" \
    -ServerName "AppVisionServer" \
    -Users @("francois", "jeanne") \
    -OutputDir "C:\Temp\OPCUA_Certs"
```

**Paramètres** :
- `-CACertName` : Nom de ta CA racine (ex: `DOMAINE-DC-CA`).
- `-ServerName` : Nom du serveur AppVision (ex: `AppVisionServer` ou son IP).
- `-Users` : Liste des utilisateurs (ex: `@("francois", "jeanne")`).
- `-OutputDir` : Dossier de sortie pour les fichiers générés (par défaut : `C:\Temp\OPCUA_Certs`).
- `-CertPassword` : Mot de passe pour les fichiers `.pfx` (par défaut : `P@ssw0rd`).

---

### **2. Déployer les certificats sur le serveur AppVision**

Suis les instructions du [`DEPLOYMENT_GUIDE.md`](DEPLOYMENT_GUIDE.md) pour :

1. Copier les fichiers `.der` générés vers les dossiers `pki` du serveur AppVision.
2. Configurer `Opc.Ua.Server.Config.xml` pour activer l'authentification par certificat.
3. Redémarrer le service AppVision OPC UA.

---

### **3. Configurer le client (UaExpert)**

1. Importe le certificat racine (`CA_Root.der`) dans **Trusted Certificates**.
2. Importe le certificat utilisateur (`{user}_cert.pfx`) dans **User Certificates**.
3. Configure la connexion avec :
   - **URL** : `opc.tcp://[IP_DU_SERVEUR]:51211/UA/OpcUAServer`
   - **Security Policy** : `Basic256Sha256`
   - **Security Mode** : `SignAndEncrypt`
   - **User Identity** : Sélectionne le certificat utilisateur.

---

## 📁 Structure des fichiers générés

Après exécution du script, le dossier de sortie (`OutputDir`) contiendra :

```
OPCUA_Certs/
├── CA_Root.der                     # Certificat racine de la CA
├── server_cert.pfx                 # Certificat serveur (avec clé privée)
├── server_cert.der                 # Certificat serveur (pour AppVision)
├── francois_cert.pfx               # Certificat utilisateur (avec clé privée)
├── francois_cert.der               # Certificat utilisateur (optionnel)
├── jeanne_cert.pfx                 # (si plusieurs utilisateurs)
├── jeanne_cert.der
├── DEPLOYMENT_REPORT.md            # Rapport de déploiement généré automatiquement
├── server_req.inf                  # Fichier de demande pour le serveur
├── server_req.req
├── francois_req.inf
├── francois_req.req
└── ...
```

---

## 🔧 Prérequis

1. **Un poste du domaine** : Avec accès à la **PKI Windows (AD CS)**.
2. **Une CA configurée** : Avec les modèles `OPC UA Server` et `OPC UA Client`.
3. **Un serveur AppVision OPC UA** : Hors domaine, avec accès à `C:\ProgramData\OPC Foundation\pki\`.
4. **Un client OPC UA** : Par exemple, **UaExpert**.
5. **Droits d'administration** : Sur le poste du domaine et le serveur AppVision.

---

## ⚠️ Notes importantes

- Les fichiers `.pfx` contiennent des **clés privées** : à conserver en sécurité.
- Le mot de passe par défaut pour les `.pfx` est `P@ssw0rd` (modifiable via `-CertPassword`).
- Les certificats générés sont valides **1 an** par défaut (configurable dans la PKI).
- Le serveur AppVision **doit être redémarré** après déploiement des certificats.

---

## 📚 Documentation

- [Guide de déploiement détaillé](DEPLOYMENT_GUIDE.md)
- [Exemple de configuration XML](Opc.Ua.Server.Config.example.xml)
- [Documentation OPC UA Security](https://opcfoundation.org/UA/Security/)
- [Guide AD CS (Microsoft Docs)](https://docs.microsoft.com/fr-fr/windows-server/identity/ad-cs/active-directory-certificate-services-overview)

---

## 💬 Support

Si tu rencontres des problèmes :
1. Vérifie les **logs du serveur AppVision** (via `Event Viewer` sur Windows).
2. Utilise **`certutil -view`** pour inspecter les certificats.
3. Contacte le support **AppVision** ou ton administrateur **AD CS**.
