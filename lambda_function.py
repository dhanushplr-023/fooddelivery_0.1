import json
import logging
import os
import boto3

dynamodb = boto3.resource("dynamodb")
sns = boto3.client("sns")
sfn = boto3.client("stepfunctions")

TABLE_NAME = os.environ["TABLE_NAME"]
SNS_TOPIC_ARN = os.environ["SNS_TOPIC_ARN"]
STATE_MACHINE_ARN = os.environ.get("STATE_MACHINE_ARN", "")

table = dynamodb.Table(TABLE_NAME)
logger = logging.getLogger()
logger.setLevel(logging.INFO)


def publish_notification(subject, body):
    """Send an email/notification via SNS."""
    sns.publish(
        TopicArn=SNS_TOPIC_ARN,
        Subject=subject,
        Message=body,
    )


def handle_new_order(message):
    """Persist a new accepted order, send confirmation email, and schedule ready/on-the-way alert."""
    order_id = message["order_id"]
    status = message.get("status", "Order Accepted")

    table.put_item(
        Item={
            "order_id": order_id,
            "customer_name": message["customer_name"],
            "phone_number": message["phone_number"],
            "delivery_address": message["delivery_address"],
            "food_item": message["food_item"],
            "quantity": message["quantity"],
            "special_instructions": message.get("special_instructions", ""),
            "status": status,
            "order_time": message["order_time"],
        }
    )
    logger.info(f"Order {order_id} saved to DynamoDB with status '{status}'.")

    publish_notification(
        subject="🍔 Order Accepted - Foodie Express",
        body=f"""Food Order Confirmation

Order ID: {order_id}
Customer Name: {message['customer_name']}
Phone Number: {message['phone_number']}
Delivery Address:
{message['delivery_address']}

Food Item: {message['food_item']}
Quantity: {message['quantity']}
Special Instructions: {message.get('special_instructions', '')}
Status: {status}
Order Time: {message['order_time']}

Your order has been accepted! We will notify you once it is ready and on the way.
""",
    )
    logger.info(f"Order Accepted SNS notification sent for Order {order_id}.")

    if STATE_MACHINE_ARN:
        sfn.start_execution(
            stateMachineArn=STATE_MACHINE_ARN,
            input=json.dumps({
                "action": "order_on_the_way",
                "order": message,
            }),
        )
        logger.info(f"Started ready/on-the-way timer for Order {order_id}.")


def handle_order_on_the_way(order):
    """Update status to Ready & On the Way and notify customer unless already delivered."""
    order_id = order["order_id"]
    existing = table.get_item(Key={"order_id": order_id}).get("Item")

    if existing and existing.get("status") == "Delivered":
        logger.info(f"Order {order_id} is already Delivered; skipping on-the-way alert.")
        return

    new_status = "Ready & On the Way"
    table.update_item(
        Key={"order_id": order_id},
        UpdateExpression="SET #s = :status",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={":status": new_status},
    )
    logger.info(f"Order {order_id} updated to '{new_status}'.")

    publish_notification(
        subject="🚚 Your Order is Ready & On the Way!",
        body=f"""Order Ready & Out for Delivery

Order ID: {order_id}
Customer Name: {order['customer_name']}
Food Item: {order['food_item']} (Qty: {order['quantity']})
Status: {new_status}

Good news! Your order is ready and is now on the way to your address:
{order['delivery_address']}

Once your food arrives, please click "OK, Food Received" on your order page.
""",
    )
    logger.info(f"On-the-way SNS notification sent for Order {order_id}.")


def handle_food_received(message):
    """Mark order Delivered in DynamoDB and send a thank-you email."""
    order_id = message["order_id"]
    delivered_time = message.get("delivered_time", "")

    table.update_item(
        Key={"order_id": order_id},
        UpdateExpression="SET #s = :status, delivered_time = :delivered_time",
        ExpressionAttributeNames={"#s": "status"},
        ExpressionAttributeValues={
            ":status": "Delivered",
            ":delivered_time": delivered_time,
        },
    )
    logger.info(f"Order {order_id} marked as Delivered in DynamoDB.")

    publish_notification(
        subject="🙏 Thanks for the Delivery - Foodie Express",
        body=f"""Delivery Confirmed - Thank You!

Order ID: {order_id}
Customer Name: {message.get('customer_name', '')}
Food Item: {message.get('food_item', '')} (Qty: {message.get('quantity', '')})
Status: Delivered
Delivered At: {delivered_time}

Thank you for confirming your delivery and ordering with Foodie Express! Enjoy your meal!
""",
    )
    logger.info(f"Thank-you SNS notification sent for Order {order_id}.")


def lambda_handler(event, context):
    # Direct invocation from AWS Step Functions timer
    if "action" in event and event["action"] == "order_on_the_way":
        handle_order_on_the_way(event["order"])
        return {"statusCode": 200, "body": "On-the-way notification processed."}

    # SQS trigger invocations
    for record in event.get("Records", []):
        message = json.loads(record["body"])
        logger.info("===== Event Received =====")
        logger.info(json.dumps(message, indent=4))

        action = message.get("action", "new_order")
        if action == "food_received":
            handle_food_received(message)
        else:
            handle_new_order(message)

    return {
        "statusCode": 200,
        "body": "Order event processed successfully.",
    }
