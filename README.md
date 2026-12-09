# Foodie Express — Serverless Food Delivery Order App

A sample food delivery web application built with **Flask** and automated on **AWS** using **Terraform** (SQS, Lambda, DynamoDB, SNS, Step Functions, and S3 Static Website Hosting).

---

## Architecture & Order Flow

```text
Flask Web App (app.py)
   │  POST /order (status: "Order Accepted")
   ▼
Amazon SQS (food-orders-queue)
   │
   ▼
AWS Lambda (lambda_function.py)
   ├──► Amazon DynamoDB (food-orders) — saves order
   ├──► Amazon SNS (food-orders-notifications) — sends "Order Accepted" email
   └──► AWS Step Functions (foodie-express-order-ready-timer)
           │  waits `order_ready_delay_seconds` (default: 60s)
           ▼
        AWS Lambda ──► updates DynamoDB to "Ready & On the Way" + sends SNS alert email

Customer clicks "✅ OK, Food Received" (POST /confirm-delivery)
   │
   ▼
Amazon SQS ──► AWS Lambda ──► updates DynamoDB to "Delivered" + sends "Thanks for the Delivery" SNS email
```

- **`frontend/`** also contains a standalone static UI deployed automatically to an **Amazon S3** static website bucket.

---

## Project Structure

```text
Food-delivery-app/
├── app.py                  # Flask backend (/ , /order , /confirm-delivery)
├── lambda_function.py      # AWS Lambda handler for SQS & Step Functions events
├── main.tf                 # Terraform configuration for all AWS resources
├── requirements.txt        # Python dependencies for Flask & boto3
├── templates/              # Flask HTML templates (index.html, success.html)
├── static/                 # Flask CSS, JS, and images
└── frontend/               # Standalone static frontend uploaded to S3
```

---

## Prerequisites

- **AWS Account** with permissions to create SQS, Lambda, DynamoDB, SNS, Step Functions, S3, and IAM resources
- **AWS CLI v2** (`aws --version`)
- **Terraform >= 1.5.0** (`terraform --version`)
- **Python 3.9+**

---

## Setup & Deployment Guide

### 1. Connect AWS CLI to Your Account
Create an IAM user with programmatic access (Access Key ID & Secret Access Key) in the AWS Console, then configure your terminal:

```powershell
aws configure
```

Enter your Access Key ID, Secret Access Key, default region `ap-south-1`, and output format `json`. Verify with:

```powershell
aws sts get-caller-identity
```

### 2. Provision AWS Infrastructure with Terraform

```powershell
terraform init
terraform apply -var="notification_email=your-email@example.com"
```

- Check your inbox and click **Confirm subscription** in the AWS SNS confirmation email to receive order notifications.
- Optional Terraform variables in `main.tf`:
  - `aws_region` (default: `"ap-south-1"`)
  - `order_ready_delay_seconds` (default: `60`)
  - `notification_email` (default: `""`)

### 3. Update `QUEUE_URL` in `app.py`
Copy the `sqs_queue_url` output printed by `terraform apply` and set it on line 10 of `app.py`:

```python
QUEUE_URL = "https://sqs.ap-south-1.amazonaws.com/<YOUR_ACCOUNT_ID>/food-orders-queue"
```

### 4. Run the Flask App Locally

On Windows PowerShell:

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
python app.py
```

On Linux / macOS:

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python app.py
```

Open `http://127.0.0.1:5000` in your browser and place an order:
1. You immediately receive the **Order Accepted** email.
2. After `order_ready_delay_seconds` (default 60s), you receive the **Ready & On the Way** email.
3. Click **`✅ OK, Food Received`** on the confirmation page to mark the order **Delivered** and receive the **Thanks for the Delivery** email.

---

## Stop & Clean Up

1. Stop the Flask server with `Ctrl + C` and exit the virtual environment:
   ```powershell
   deactivate
   ```
2. Destroy all AWS resources created by Terraform:
   ```powershell
   terraform destroy
   ```
