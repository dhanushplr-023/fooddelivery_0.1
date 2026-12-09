from flask import Flask, render_template, request
import boto3
import json
from datetime import datetime, timezone
import uuid

app = Flask(__name__)

# Replace this with your SQS Queue URL
QUEUE_URL = "https://sqs.ap-south-1.amazonaws.com/768728889258/food-orders-queue"

# Create SQS Client
sqs = boto3.client("sqs", region_name="ap-south-1")


@app.route("/")
def home():
    return render_template("index.html")


@app.route("/order", methods=["POST"])
def order():

    customer_name = request.form.get("customer_name")
    phone_number = request.form.get("phone_number")
    delivery_address = request.form.get("delivery_address")
    food_item = request.form.get("food_item")
    other_food = request.form.get("other_food")
    quantity = request.form.get("quantity")
    special_instructions = request.form.get("special_instructions")

    # If user selected "Other"
    if food_item == "Other" and other_food:
        food_item = other_food

    order_data = {
        "action": "new_order",
        "order_id": str(uuid.uuid4()),
        "customer_name": customer_name,
        "phone_number": phone_number,
        "delivery_address": delivery_address,
        "food_item": food_item,
        "quantity": quantity,
        "special_instructions": special_instructions,
        "status": "Order Accepted",
        "order_time": datetime.now(timezone.utc).isoformat(),
    }

    sqs.send_message(
        QueueUrl=QUEUE_URL,
        MessageBody=json.dumps(order_data)
    )

    return render_template(
        "success.html",
        order=order_data,
        delivery_confirmed=False,
    )


@app.route("/confirm-delivery", methods=["POST"])
def confirm_delivery():

    order_data = {
        "action": "food_received",
        "order_id": request.form.get("order_id"),
        "customer_name": request.form.get("customer_name"),
        "phone_number": request.form.get("phone_number"),
        "delivery_address": request.form.get("delivery_address"),
        "food_item": request.form.get("food_item"),
        "quantity": request.form.get("quantity"),
        "status": "Delivered",
        "delivered_time": datetime.now(timezone.utc).isoformat(),
    }

    sqs.send_message(
        QueueUrl=QUEUE_URL,
        MessageBody=json.dumps(order_data)
    )

    return render_template(
        "success.html",
        order=order_data,
        delivery_confirmed=True,
    )


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)
