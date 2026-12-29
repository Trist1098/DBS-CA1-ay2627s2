// TODO: Implement the necessary code to retrieve and
// display all reviews for a product, along with their comments.
document.addEventListener("DOMContentLoaded", async () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const message = document.getElementById("message");
  try {
    const { reviews } = await shopRequest("/api/review");
    const cards = reviews.map(review => {
      const card = reviewCard(review);
      const actions = shopElement("div", undefined, "review-actions");
      actions.append(
        shopLink("View product", `/product/retrieve/?id=${review.productId}`),
        shopLink("Edit", `/review/update/?id=${review.id}`),
        shopLink("Delete", `/review/delete/?id=${review.id}`)
      );
      card.append(actions);
      return card;
    });
    document.getElementById("reviews").replaceChildren(...cards);

    const saved = { created: "Review posted.", updated: "Review updated.", deleted: "Review deleted." };
    const status = saved[new URLSearchParams(location.search).get("status")];
    message.textContent = typeof status === "string" ? status : reviews.length ? "" : "You have no reviews yet.";
  } catch (error) {
    message.textContent = error.message;
  }
});
