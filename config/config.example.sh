# Copy OUTSIDE the repository to ~/.config/multi-cloud-backup/config.sh.
# This is trusted shell code; never source a config supplied by an untrusted party.
# Replace every CHANGE_ME value locally. Never commit the populated file.
AWS_REPO='s3:s3.amazonaws.com/CHANGE_ME_AWS_BUCKET/restic'
AZURE_REPO='azure:CHANGE_ME_CONTAINER:/restic'
GCS_REPO='gs:CHANGE_ME_GCS_BUCKET:/restic'
export AWS_ACCESS_KEY_ID='CHANGE_ME'
export AWS_SECRET_ACCESS_KEY='CHANGE_ME'
# For temporary AWS credentials, also supply AWS_SESSION_TOKEN via a secure mechanism.
export AZURE_ACCOUNT_NAME='CHANGE_ME'
export AZURE_ACCOUNT_KEY='CHANGE_ME'
export GOOGLE_PROJECT_ID='CHANGE_ME'
export GOOGLE_APPLICATION_CREDENTIALS="$HOME/.config/multi-cloud-backup/gcs-credentials.json"
# Separate repository passwords, stored in mode-600 files outside Git.
AWS_PASSWORD_FILE="$HOME/.config/multi-cloud-backup/aws.pass"
AZURE_PASSWORD_FILE="$HOME/.config/multi-cloud-backup/azure.pass"
GCS_PASSWORD_FILE="$HOME/.config/multi-cloud-backup/gcs.pass"
# Start with non-sensitive test data. Add only authorized paths.
SOURCES=("$HOME/backup-data")
BACKUP_HOST="$(hostname)"
