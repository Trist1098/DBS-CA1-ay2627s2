// TODO: Implement the code to delete a review and its associated comments
document.addEventListener("DOMContentLoaded", async () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }

  const reviewId = new URLSearchParams(location.search).get("id");
  const message = document.getElementById("message");
  const form = document.getElementById("reviewForm");

  try {
    const review = await getOwnedReview(reviewId);
    document.getElementById("reviews").append(reviewCard(review));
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
      await shopRequest(`/api/review/${encodeURIComponent(reviewId)}`, { method: "DELETE" });
      location.assign("/review/retrieve/all/?status=deleted");
    } catch (error) {
      message.textContent = error.message;
      button.disabled = false;
    }
  });

  message.textContent = "";
  form.hidden = false;
});
