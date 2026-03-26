GCP setup for IPv6 exploration
================================================================================

Manual setup of GCP resources using the Google Cloud CLI.


GCP region: `australia-southeast2`

Install GCP CLI:
```bash
curl -O https://dl.google.com/dl/cloudsdk/channels/rapid/install_google_cloud_sdk.bash
chmod +x install_google_cloud_sdk.bash
./install_google_cloud_sdk.bash
```

Init project:
```bash
gcloud init   # follow the prompts to log in and set a default project
# project name: ipv6-exploration
```

```bash
# store project ID in env var
export PROJECT_ID=$(gcloud config get-value project)
```

Enable Google Compute API for project via console:
https://console.developers.google.com/apis/api/compute.googleapis.com/overview?project=ipv6-exploration

Create test bucket:
```bash
gcloud storage buckets create gs://umccr-ipv6-exploration-bucket \
  --location=australia-southeast2 \
  --uniform-bucket-level-access
```

Create service account and key:
```bash
# Create the service account
gcloud iam service-accounts create ipv6-exploration-rclone \
  --display-name="IPv6 exploration RClone service"

# List service accounts
gcloud iam service-accounts list
```

```bash
# Grant it access to the bucket
gcloud storage buckets add-iam-policy-binding gs://umccr-ipv6-exploration-bucket \
  --member="serviceAccount:ipv6-exploration-rclone@ipv6-exploration.iam.gserviceaccount.com" \
  --role="roles/storage.objectAdmin"
```

```bash
# Download a JSON key — you'll upload this to the EC2 instance later
gcloud iam service-accounts keys create ./.local/ipv6-exploration-service-key.json \
  --iam-account=ipv6-exploration-rclone@ipv6-exploration.iam.gserviceaccount.com
```
