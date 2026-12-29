// TODO: Implement the code for the review update functionality
document.addEventListener("DOMContentLoaded", async () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const reviewId = new URLSearchParams(location.search).get("id");
  const message = document.getElementById("message");
  const form = document.getElementById("reviewForm");
  const rating = document.getElementById("rating");
  const text = document.getElementById("reviewText");

  try {
    const review = await getOwnedReview(reviewId);
    document.getElementById("productName").textContent = review.productName;
    rating.value = review.rating;
    text.value = review.reviewText;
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
      await shopRequest(`/api/review/${encodeURIComponent(reviewId)}`, {
        method: "PATCH",
        body: { rating: Number(rating.value), reviewText: text.value },
      });
      location.assign("/review/retrieve/all/?status=updated");
    } catch (error) {
      message.textContent = error.message;
      button.disabled = false;
    }
  });

  message.textContent = "";
  form.hidden = false;
});
