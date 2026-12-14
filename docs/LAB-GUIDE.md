# Multi-Cloud Backup | Public technical lab

## 1. Prerequisites

Use a Linux client with Bash, Restic, OpenSSL, coreutils and util-linux (flock), outbound HTTPS and access to three billing-enabled cloud accounts. Use an ordinary dedicated backup user with read access only to the intended sources. The scripts target Linux; native Windows/macOS automation is not supplied.

Ubuntu/Debian: `sudo apt update && sudo apt install restic openssl util-linux coreutils -y`.
On Rocky/RHEL, enable the appropriate supported repository (EPEL if required) and install `restic openssl util-linux coreutils` with dnf. Check `restic version`. Cloud CLIs are optional; console provisioning is sufficient. Set budgets and use small test files.

## 2. AWS S3

Create a globally unique bucket in your chosen region. Enable Block Public Access and use Standard storage initially. Versioning is optional and can increase costs. Create a dedicated identity scoped to the bucket and `restic/` prefix. Replace `CHANGE_ME_AWS_BUCKET` in `policies/aws-bucket-policy.template.json` in a private working copy, then attach the policy to the backup identity. It permits deletion for Restic maintenance; it is not immutable. Use short-lived credentials when possible. If using access keys, store them only in the private config. Set `AWS_REPO` to `s3:s3.amazonaws.com/YOUR_BUCKET/restic` (adjust endpoint if needed).

## 3. Azure Blob Storage

Create a dedicated resource group and StorageV2 account with public blob access disabled, secure transfer required, and an appropriate redundancy option. Start with Hot tier. Create a private container. Configure `AZURE_ACCOUNT_NAME`, `AZURE_ACCOUNT_KEY` and `AZURE_REPO=azure:YOUR_CONTAINER:/restic` in the local config. The account-key example has broad permissions; use a dedicated account and rotate keys as needed. A supported identity-based alternative may be used after checking your Restic version. Do not enable automatic Archive transitions for the active repository.

## 4. Google Cloud Storage

Create a dedicated bucket in an appropriate region, Standard class, uniform bucket-level access and public access prevention. Grant the backup identity bucket-scoped object administration permissions (and bucket metadata read access if required by the client). Use application default credentials or a dedicated service account. If a key JSON is required, store it outside Git with mode 600. Set `GOOGLE_PROJECT_ID`, `GOOGLE_APPLICATION_CREDENTIALS` (if using a file), and `GCS_REPO=gs:YOUR_BUCKET:/restic`. Never publish the JSON key. Check regional charges and access policies.

## 5. Configure the backup client

Clone to `~/multi-cloud-backup`, enter the directory and run:

```bash
umask 077
mkdir -p ~/.config/multi-cloud-backup ~/backup-data
chmod 700 ~/.config/multi-cloud-backup
cp -n config/config.example.sh ~/.config/multi-cloud-backup/config.sh
chmod 600 ~/.config/multi-cloud-backup/config.sh
for provider in aws azure gcs; do
  file="$HOME/.config/multi-cloud-backup/$provider.pass"
  if [ ! -e "$file" ]; then
    (set -o noclobber; openssl rand -base64 32 > "$file")
  fi
  chmod 600 "$file"
done
```

Install openssl first if missing. Save the generated passwords securely in a separate recovery location. Do not regenerate passwords for existing repositories. Edit the private config using a local editor. Set all resource names and authentication variables, or adapt the config to supported temporary identity credentials. The GCS credential path in the example is only needed when using a credential file. Use `SOURCES` as a Bash array of absolute paths. Do not include the credential directory in your test sources.

## 6. Initialize and run backups

```bash
printf 'public lab test data
' > ~/backup-data/sample.txt
scripts/multicloud-backup.sh init aws
scripts/multicloud-backup.sh init azure
scripts/multicloud-backup.sh init gcs
scripts/multicloud-backup.sh backup
scripts/multicloud-backup.sh snapshots
```

Initialize only new, empty repository prefixes. Never initialize over an existing repository or replace its password. Add a second small file and repeat the backup to observe deduplication and snapshot history. The wrapper attempts all three providers and returns failure if any operation fails. A failed run can still have successful backups on other providers.

## 7. Integrity and recovery

```bash
scripts/multicloud-backup.sh check
# Optional: downloads data and can incur charges
scripts/multicloud-backup.sh deep-check
# Choose a new path that does not exist
scripts/multicloud-backup.sh restore aws latest "$HOME/restore-test-aws"
```

Inspect restored files under the target (Restic preserves the backed-up path hierarchy), compare checksums against known test data, and repeat for Azure and GCS using different targets. The restore command filters latest by the configured host and multicloud tag. For older backups not created by this wrapper, use an explicit Restic restore command with the correct private credentials and snapshot. Do not delete source files to demonstrate recovery. Metadata checks are not full data verification. Record actual recovery times and results locally.

## 8. Schedule daily backups

The user service assumes the repository is at `~/multi-cloud-backup` and the default config path is used. Do not use sudo for these user units.

```bash
mkdir -p ~/.config/systemd/user
cp systemd/multicloud-backup.{service,timer} ~/.config/systemd/user/
systemctl --user daemon-reload
systemctl --user start multicloud-backup.service
systemctl --user enable --now multicloud-backup.timer
systemctl --user list-timers multicloud-backup.timer
journalctl --user -u multicloud-backup.service -n 30
```

The timer runs daily at 02:30 local time, with missed-run catch-up when the user manager starts. For unattended execution after logout, an administrator may enable lingering (`sudo loginctl enable-linger "$USER"`) after reviewing policy. Use either this timer or a cron job, not both. Cron alternative: `30 2 * * * /home/YOUR_USER/multi-cloud-backup/scripts/multicloud-backup.sh backup` (replace path and ensure PATH includes restic). Logs may contain paths; do not publish them. Monitor failures and test the scheduler on the target host.

## 9. Retention and pruning

The original policy retains the last 7 snapshots, 7 daily, 4 weekly, 12 monthly and 3 yearly snapshots, combined according to Restic retention rules and snapshot groups. The wrapper scopes retention to the configured host and `multicloud` tag. Preview first:

```bash
scripts/multicloud-backup.sh retention-preview
# Destructive: run only after reviewing preview and verifying recovery
scripts/multicloud-backup.sh retention-apply aws --confirm
```

Repeat separately for azure and gcs if intended. Pruning can incur storage and retrieval costs. It is deliberately excluded from the daily timer. Do not use cloud lifecycle deletion rules on live repository objects.

## 10. Shutdown and cleanup

Disable the timer with `systemctl --user disable --now multicloud-backup.timer`. Check whether a backup is still running before changing credentials or storage. Preserve password files and verified recovery copies. Review cloud billing and remove only dedicated lab resources when no longer needed. See SECURITY.md for further guidance.
