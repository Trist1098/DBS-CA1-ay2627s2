const reviewNavigation = document.querySelector(".shop-page .storefront-nav");
if (reviewNavigation) {
  reviewNavigation.querySelector("#navUsername").textContent = localStorage.getItem("username") || "User";
  reviewNavigation.querySelector(".btn-logout").addEventListener("click", () => {
    localStorage.clear();
    window.location.href = "/auth/login";
  });
}

async function shopRequest(url, { method = "GET", body } = {}) {
  const token = localStorage.getItem("token");
  const headers = { Authorization: `Bearer ${token}` };
  if (body !== undefined) headers["Content-Type"] = "application/json";
  const response = await fetch(url, { method, headers, body: JSON.stringify(body) });
  if (response.status === 401) window.location.replace("/auth/login");
  const data = await response.json();
  if (!response.ok) throw new Error(data.message || "The request could not be completed.");
  return data;
}

function shopElement(tag, text, className) {
  const element = document.createElement(tag);
  if (text !== undefined) element.textContent = text;
  if (className) element.className = className;
  return element;
}

function shopLink(text, href) {
  const link = shopElement("a", text);
  link.href = href;
  return link;
}

async function getOwnedReview(reviewId) {
  const { reviews } = await shopRequest("/api/review");
  const review = reviews.find(item => String(item.id) === reviewId);
  if (!review) throw new Error("No matching review was found for your account.");
  return review;
}

function reviewCard(review) {
  const card = shopElement("article", undefined, "review-card");
  card.append(
    shopElement("h2", review.productName || "Product"),
    shopElement("p", `${review.rating}/5 · Updated ${new Date(review.updatedAt).toLocaleString()}`),
    shopElement("p", review.reviewText)
  );
  return card;
}
