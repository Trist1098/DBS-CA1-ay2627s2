// TODO: Implement the necessary code for create review functionality
document.addEventListener("DOMContentLoaded", async () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const message = document.getElementById("message");
  const form = document.getElementById("reviewForm");
  const productSelect = document.getElementById("product");
  const params = new URLSearchParams(location.search);

  try {
    const { products } = await shopRequest("/api/product/retrieve/all");
    for (const product of products) {
      productSelect.add(new Option(product.name || "Product", product.id));
    }
    const selectedId = params.get("productId") ?? localStorage.getItem("selectedProductId");
    localStorage.removeItem("selectedProductId");
    localStorage.removeItem("selectedProductName");
    if (products.some(product => String(product.id) === selectedId)) {
      productSelect.value = selectedId;
    }
  } catch (error) {
    message.textContent = error.message;
    return;
  }

  form.addEventListener("submit", async event => {
    event.preventDefault();
    const button = form.querySelector("button");
    button.disabled = true;
    message.textContent = "Saving…";
    try {
      await shopRequest("/api/review", {
        method: "POST",
        body: {
          productId: Number(productSelect.value),
          rating: Number(document.getElementById("rating").value),
          reviewText: document.getElementById("reviewText").value,
        },
      });
      location.assign("/review/retrieve/all/?status=created");
    } catch (error) {
      message.textContent = error.message;
      button.disabled = false;
    }
  });

  message.textContent = "";
  form.hidden = false;
});
