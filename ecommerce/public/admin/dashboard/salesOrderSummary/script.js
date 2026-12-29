// Basic instructions are provided to guide students.
// Students are required to implement any additional code deem necessary
// for their app to work.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  // Set default date range: last 6 months to today
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
});

function formatDate(date) {
  return date.toISOString().split("T")[0];
}

// =============================================================
// TODO: Implement this function to load the sales order summary
// This function should:
// 1. Read the filter values from the form
// 2. Send a GET request to the API endpoint with the filters
// 3. Display the results in the table 
// 4. Update the stat cards with the summary data
// =============================================================
async function loadSummary() {
  const searchButton = document.querySelector(".btn-search");
  if (searchButton.disabled) return;

  const resetButton = document.querySelector(".btn-reset");
  const exportButton = document.querySelector(".btn-export");
  const msgEl = document.getElementById("message");
  const params = new URLSearchParams({
    startDate: document.getElementById("startDate").value,
    endDate: document.getElementById("endDate").value,
    productType: document.getElementById("productCategory").value,
    sortBy: document.getElementById("sortBy").value,
    gender: document.getElementById("genderFilter").value,
    status: document.getElementById("statusFilter").value,
    groupBy: document.getElementById("groupBy").value,
  });

  searchButton.disabled = true;
  resetButton.disabled = true;
  exportButton.disabled = true;
  showMessage(msgEl, "Loading sales summary…", "");

  try {
    const { summary } = await shopRequest("/api/admin/sales-summary?" + params);
    renderTable(summary.rows);
    updateStatCards(summary.rows);
    msgEl.className = "message hidden";
  } catch (error) {
    showMessage(msgEl, error.message, "error");
  } finally {
    searchButton.disabled = false;
    resetButton.disabled = false;
    exportButton.disabled = false;
  }
}

// =============================================================
// TODO: Implement this function to render the table
// This function should:
// 1. Accept an array of rows as a parameter
// 2. Loop through the rows and generate HTML table rows
// 3. Dispaly the rows in the table body
// =============================================================
function renderTable(rows) {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = `${rows.length} record${rows.length !== 1 ? "s" : ""} found`;

  if (rows.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="10" class="table-placeholder">
          <div class="placeholder-content">
            <div class="placeholder-icon">🔍</div>
            <p>No records match your filter criteria.</p>
          </div>
        </td>
      </tr>`;
    return;
  }

  const statusClasses = {
    COMPLETED: "status-completed",
    PACKING: "status-packing",
    CANCELLED: "status-cancelled",
  };
  tbody.replaceChildren(...rows.map(row => {
    const tr = shopElement("tr");
    const order = shopElement("strong", `#${row.orderId}`);
    const date = new Date(row.orderDatetime).toLocaleDateString("en-SG", {
      day: "2-digit", month: "short", year: "numeric",
    });
    const gender = { M: "Male", F: "Female" }[row.gender];
    const category = shopElement("span", row.productType || "–", "status-badge");
    category.style.background = "#e8f4fd";
    category.style.color = "#1b6ca8";
    const total = shopElement("strong", `S$${Number(row.totalAmount).toFixed(2)}`);
    const status = shopElement("span", row.status || "–", "status-badge");
    if (Object.hasOwn(statusClasses, row.status)) status.classList.add(statusClasses[row.status]);

    const values = [
      order, date, row.customerName, gender, row.productName, category, row.quantity,
      `S$${Number(row.unitPrice).toFixed(2)}`, total, status,
    ];
    for (const value of values) {
      const cell = shopElement("td");
      cell.append(value ?? "–");
      tr.append(cell);
    }
    return tr;
  }));
}

// =============================================================
// TODO: Implement this function to update the stat cards
// This function should:
// 1. Accept an array of rows as a parameter
// 2. Calculate the total orders, total revenue, total customers
//    and average order value 
// 3. Display the values in the stat cards
// =============================================================
function updateStatCards(rows) {
  const completedRows = rows.filter((r) => r.status === "COMPLETED");

  const totalOrders = new Set(rows.map((r) => r.orderId || r.id)).size;
  const totalRevenue = completedRows.reduce((sum, r) => sum + parseFloat(r.totalAmount || 0), 0);
  const totalCustomers = new Set(rows.map((r) => r.customerName || r.username)).size;
  const avgOrder = totalOrders > 0 ? totalRevenue / totalOrders : 0;

  document.getElementById("statTotalOrders").textContent = totalOrders;
  document.getElementById("statTotalRevenue").textContent = `S$${totalRevenue.toFixed(2)}`;
  document.getElementById("statTotalCustomers").textContent = totalCustomers;
  document.getElementById("statAvgOrder").textContent = `S$${avgOrder.toFixed(2)}`;
}

function clearTable() {
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = "No data loaded";
  tbody.innerHTML = `
    <tr>
      <td colspan="10" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;

  // Reset stat cards
  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => {
      document.getElementById(id).textContent = "–";
    });
}

function resetFilters() {
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("productCategory").value = "";
  document.getElementById("sortBy").value = "order_date";
  document.getElementById("genderFilter").value = "";
  document.getElementById("statusFilter").value = "";
  document.getElementById("groupBy").value = "none";
  updateGroupSortOptions();

  clearTable();
  document.getElementById("message").className = "message hidden";
}

function updateGroupSortOptions() {
  const sort = document.getElementById("sortBy");
  const grouped = document.getElementById("groupBy").value !== "none";
  const options = document.getElementById("groupSortOptions");
  if (!grouped && ["order_count", "name"].includes(sort.value)) sort.value = "order_date";
  options.hidden = !grouped;
  options.disabled = !grouped;
}

function csvCell(value) {
  const safe = /^\s*[=+@\-]/.test(value) ? "'" + value : value;
  return '"' + safe.replaceAll('"', '""') + '"';
}

// =============================================================
// TODO: Implement this function to export the table as CSV
// This function should:
// 1. Read the table rows from the HTML table
// 2. Convert the rows to CSV format
// 3. Trigger a file download
// =============================================================
function exportCSV() {
  const table = document.getElementById("summaryTable");
  if (table.querySelector(".table-placeholder")) {
    showMessage(document.getElementById("message"), "No data to export. Please search first.", "error");
    return;
  }

  const csv = Array.from(table.rows, row =>
    Array.from(row.cells, cell => csvCell(cell.textContent.trim())).join(",")
  ).join("\r\n");
  const url = URL.createObjectURL(new Blob([csv], { type: "text/csv;charset=utf-8" }));
  const link = shopLink("Download sales summary", url);
  link.download = "sales-summary.csv";
  document.body.append(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 0);
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}