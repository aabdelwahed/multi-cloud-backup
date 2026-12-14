# Multi-Cloud Backup Strategy v1.0

Encrypted, deduplicated backups across AWS S3, Azure Blob Storage and Google Cloud Storage using [Restic](https://restic.net/).

## Overview

A hands-on disaster recovery lab by Ahmed Abdelwahed. One Linux backup client writes independent encrypted repositories to three cloud providers. The project demonstrates backup automation, retention planning, integrity checks and recovery without a dedicated backup appliance.

```mermaid
flowchart TD
    A[Linux backup client] --> B[Restic: encrypt and deduplicate]
    B --> C[AWS S3: private repository]
    B --> D[Azure Blob: private repository]
    B --> E[Google Cloud Storage: private repository]
    C --> F[Integrity checks and restore drills]
    D --> F
    E --> F
    G[systemd timer] --> A
```

## Features

- Three independent repositories with client-side encryption and per-repository deduplication.
- Separate password files and provider credentials stored outside Git.
- Daily backup automation with a local concurrency lock and per-provider failure reporting.
- Snapshot listing, integrity checks, optional data checks and isolated restore drills.
- Retention preview and explicitly confirmed pruning, separate from scheduled backup.
- Private storage and scoped IAM guidance.

## Quick start

1. Read [the lab guide](docs/LAB-GUIDE.md) and provision dedicated private cloud storage.
2. Install Restic and the Linux dependencies. Clone this repository into `~/multi-cloud-backup`.
3. Create a private configuration directory and copy the example:

   ```bash
   umask 077
   mkdir -p ~/.config/multi-cloud-backup ~/backup-data
   chmod 700 ~/.config/multi-cloud-backup
   cp -n config/config.example.sh ~/.config/multi-cloud-backup/config.sh
   chmod 600 ~/.config/multi-cloud-backup/config.sh
   ```

4. Populate the configuration and password files locally. Never commit them. Follow the guide for the provider-specific authentication steps.
5. Initialize each new repository once, then back up and verify:

   ```bash
   scripts/multicloud-backup.sh init aws
   scripts/multicloud-backup.sh init azure
   scripts/multicloud-backup.sh init gcs
   scripts/multicloud-backup.sh backup
   scripts/multicloud-backup.sh snapshots
   scripts/multicloud-backup.sh check
   ```

6. Perform a restore drill and enable the optional user systemd timer only after manual tests succeed.

## Documentation

- [Step-by-step lab](docs/LAB-GUIDE.md)
- [Public PDF guide](docs/Multi-Cloud-Backup-Lab-Public.pdf)
- [Security and cost notes](docs/SECURITY.md)
- [Validation status](docs/VALIDATION.md)

## Scope and limitations

The original hands-on lab documented successful cloud backups, repository checks and an AWS restore drill. The public edition is a sanitized adaptation with newly written automation; see validation notes for what was tested. It is not a certified production backup solution. Independent repositories do not guarantee immutability, application-consistent snapshots, a particular RPO/RTO, or zero cloud costs. A compromised backup client may have access to all three repositories. Archive tiers are deliberately not enabled for active repositories.

No original console screenshots, actual resource names, credential values or private data are included. No open-source license has been selected for this repository yet; Restic has its own license.
