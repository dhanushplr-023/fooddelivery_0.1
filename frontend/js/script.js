// ================================
// DOM Elements
// ================================

const foodSelect = document.getElementById("food_item");
const otherFoodDiv = document.getElementById("otherFoodDiv");
const preview = document.getElementById("foodPreview");

// ================================
// Food Images
// ================================

const foodImages = {
    "Margherita Pizza": "pizza.png",
    "Farmhouse Pizza": "pizza.png",
    "Pepperoni Pizza": "pizza.png",
    "Veg Burger": "burger.png",
    "Chicken Burger": "burger.png",
    "French Fries": "fries.png",
    "White Sauce Pasta": "pasta.png",
    "Hakka Noodles": "noodles.png",
    "Mexican Wrap": "wrap.png",
    "Cold Coffee": "coffee.png",
    "Other": "default-food.png"
};

// ================================
// Dropdown Change
// ================================

if (foodSelect) {
    foodSelect.addEventListener("change", updateFoodPreview);
}

// ================================
// Update Preview
// ================================

function updateFoodPreview() {
    if (!foodSelect) return;
    const selectedFood = foodSelect.value;

    if (otherFoodDiv) {
        if (selectedFood === "Other") {
            otherFoodDiv.style.display = "block";
        } else {
            otherFoodDiv.style.display = "none";
        }
    }

    if (preview && foodImages[selectedFood]) {
        preview.src = "images/" + foodImages[selectedFood];
    }
}

// ================================
// Menu Card Button
// ================================

function selectFood(foodName) {
    if (foodSelect) {
        foodSelect.value = foodName;
        updateFoodPreview();
    }

    const orderSection = document.getElementById("order");
    if (orderSection) {
        orderSection.scrollIntoView({
            behavior: "smooth"
        });
    }
}

// =========================
// Quantity Controls
// =========================

function increaseQty() {
    const qty = document.getElementById("quantity");
    if (qty && parseInt(qty.value) < 10) {
        qty.value = parseInt(qty.value) + 1;
    }
}

function decreaseQty() {
    const qty = document.getElementById("quantity");
    if (qty && parseInt(qty.value) > 1) {
        qty.value = parseInt(qty.value) - 1;
    }
}

// ==============================
// Loading Animation & Form Submission
// ==============================

const orderForm = document.getElementById("orderForm") || document.querySelector("form");

if (orderForm) {
    orderForm.addEventListener("submit", function (e) {
        const btn = document.getElementById("orderBtn");
        const spinner = document.getElementById("loadingSpinner");

        if (btn) {
            btn.disabled = true;
            btn.innerHTML = "Processing Order...";
        }

        if (spinner) {
            spinner.style.display = "block";
        }
    });
}
