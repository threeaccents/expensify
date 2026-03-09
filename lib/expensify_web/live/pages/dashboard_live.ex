defmodule ExpensifyWeb.DashboardLive do
  use ExpensifyWeb, :live_view

  alias Expensify.Budget
  alias Expensify.Expenses
  alias ExpensifyWeb.Forms.BudgetForm

  def mount(_params, session, socket) do
    case session["current_user_id"] do
      nil ->
        {:ok, push_navigate(socket, to: ~p"/login")}

      _user_id ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(Expensify.PubSub, "expenses:new")
          Phoenix.PubSub.subscribe(Expensify.PubSub, "budget:updated")
        end

        socket =
          socket
          |> load_dashboard_data()
          |> assign(:editing_budget, false)
          |> assign(:budget_form, build_budget_form(nil))

        {:ok, socket}
    end
  end

  def handle_info({:expense_logged, _expense}, socket) do
    {:noreply, load_dashboard_data(socket)}
  end

  def handle_info({:budget_updated, _budget}, socket) do
    {:noreply, load_dashboard_data(socket)}
  end

  def handle_event("edit_budget", _params, socket) do
    budget = socket.assigns.budget
    form = build_budget_form(budget)
    {:noreply, socket |> assign(:editing_budget, true) |> assign(:budget_form, form)}
  end

  def handle_event("cancel_budget_edit", _params, socket) do
    {:noreply, assign(socket, :editing_budget, false)}
  end

  def handle_event("save_budget", %{"budget_form" => params}, socket) do
    changeset = BudgetForm.changeset(%BudgetForm{}, params)

    case changeset.valid? do
      false ->
        {:noreply, assign(socket, :budget_form, to_form(changeset, as: :budget_form))}

      true ->
        income = Ecto.Changeset.get_field(changeset, :monthly_income_usd)
        savings_goal = Ecto.Changeset.get_field(changeset, :monthly_savings_goal_usd)

        case Budget.update(%{monthly_income_usd: income, monthly_savings_goal_usd: savings_goal}) do
          {:ok, _budget} ->
            socket =
              socket
              |> assign(:editing_budget, false)
              |> load_dashboard_data()

            {:noreply, socket}

          {:error, _reason} ->
            {:noreply, put_flash(socket, :error, "Failed to update budget.")}
        end
    end
  end

  defp build_budget_form(nil) do
    BudgetForm.changeset(%BudgetForm{}, %{}) |> to_form(as: :budget_form)
  end

  defp build_budget_form(budget) do
    BudgetForm.changeset(%BudgetForm{}, %{
      monthly_income_usd: budget.monthly_income_usd,
      monthly_savings_goal_usd: budget.monthly_savings_goal_usd
    })
    |> to_form(as: :budget_form)
  end

  defp load_dashboard_data(socket) do
    now = DateTime.utc_now()

    current_month_start =
      DateTime.new!(Date.new!(now.year, now.month, 1), ~T[00:00:00], "Etc/UTC")

    {last_year, last_month} =
      if now.month == 1, do: {now.year - 1, 12}, else: {now.year, now.month - 1}

    last_month_start = DateTime.new!(Date.new!(last_year, last_month, 1), ~T[00:00:00], "Etc/UTC")
    last_month_end = DateTime.add(current_month_start, -1, :second)

    {:ok, current} =
      Expenses.query_expenses(%{
        start_date: current_month_start,
        end_date: now,
        aggregation: "sum"
      })

    {:ok, last} =
      Expenses.query_expenses(%{
        start_date: last_month_start,
        end_date: last_month_end,
        aggregation: "sum"
      })

    breakdown = Expenses.category_breakdown(current_month_start, now)
    recent = Expenses.list_recent_expenses(20)
    budget = Budget.current_budget()

    top_category =
      Enum.max_by(breakdown, fn b -> Decimal.to_float(b.total || Decimal.new(0)) end, fn ->
        nil
      end)

    current_total = current.total || Decimal.new(0)
    last_total = last.total || Decimal.new(0)
    pct_change = calculate_pct_change(current_total, last_total)

    budget_status = compute_budget_status(budget, current_total)

    socket
    |> assign(:page_title, "Dashboard")
    |> assign(:current_month_total, current_total)
    |> assign(:last_month_total, last_total)
    |> assign(:pct_change, pct_change)
    |> assign(:breakdown, breakdown)
    |> assign(:top_category, top_category)
    |> assign(:budget, budget)
    |> assign(:budget_status, budget_status)
    |> stream(:recent_expenses, recent, reset: true)
  end

  defp compute_budget_status(nil, _current_total), do: nil

  defp compute_budget_status(budget, current_total) do
    safe_to_spend = budget.safe_to_spend_usd
    remaining = Decimal.sub(safe_to_spend, current_total)
    over_budget = Decimal.compare(remaining, Decimal.new(0)) == :lt

    pct_used =
      if Decimal.equal?(safe_to_spend, Decimal.new(0)) do
        Decimal.new(100)
      else
        current_total
        |> Decimal.div(safe_to_spend)
        |> Decimal.mult(100)
        |> Decimal.round(1)
      end

    %{
      safe_to_spend: safe_to_spend,
      remaining: remaining,
      over_budget: over_budget,
      pct_used: pct_used
    }
  end

  defp calculate_pct_change(current, last) do
    if Decimal.equal?(last, Decimal.new(0)) do
      nil
    else
      current
      |> Decimal.sub(last)
      |> Decimal.div(last)
      |> Decimal.mult(Decimal.new(100))
      |> Decimal.round(1)
    end
  end

  defp format_amount(nil), do: "$0.00"

  defp format_amount(amount) do
    "$#{amount |> Decimal.round(2) |> Decimal.to_string()}"
  end

  defp time_ago(nil), do: ""

  defp time_ago(dt) do
    diff = DateTime.diff(DateTime.utc_now(), dt, :second)

    cond do
      diff < 60 -> "just now"
      diff < 3600 -> "#{div(diff, 60)}m ago"
      diff < 86_400 -> "#{div(diff, 3600)}h ago"
      true -> Calendar.strftime(dt, "%b %d")
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-6">
        <%!-- Page header --%>
        <div class="flex items-center justify-between">
          <div>
            <h1 class="text-2xl font-bold tracking-tight">Dashboard</h1>
            <p class="text-sm text-base-content/60 mt-0.5">
              {Calendar.strftime(DateTime.utc_now(), "%B %Y")}
            </p>
          </div>
          <.link navigate={~p"/login"} class="btn btn-ghost btn-sm text-xs">
            Sign out
          </.link>
        </div>

        <%!-- Summary cards --%>
        <div class="grid grid-cols-2 gap-3">
          <%!-- Monthly total card --%>
          <div
            id="monthly-total-card"
            class="col-span-2 card bg-primary text-primary-content rounded-2xl p-5 shadow-sm"
          >
            <p class="text-xs font-medium opacity-80 uppercase tracking-wider">This Month</p>
            <p class="text-3xl font-bold mt-1">{format_amount(@current_month_total)}</p>
            <%= if @pct_change do %>
              <p class="text-xs mt-2 opacity-80">
                <%= if Decimal.compare(@pct_change, Decimal.new(0)) == :gt do %>
                  ▲ {Decimal.to_string(@pct_change)}% vs last month
                <% else %>
                  ▼ {Decimal.to_string(Decimal.abs(@pct_change))}% vs last month
                <% end %>
              </p>
            <% else %>
              <p class="text-xs mt-2 opacity-60">First month of tracking</p>
            <% end %>
          </div>

          <%!-- Top category card --%>
          <div
            id="top-category-card"
            class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
          >
            <p class="text-xs font-medium text-base-content/60 uppercase tracking-wider">
              Top Category
            </p>
            <%= if @top_category do %>
              <p class="text-xl mt-1">{@top_category.emoji || "📦"}</p>
              <p class="text-sm font-semibold mt-0.5">{@top_category.name || "Uncategorized"}</p>
              <p class="text-xs text-base-content/60">{format_amount(@top_category.total)}</p>
            <% else %>
              <p class="text-sm mt-2 text-base-content/40">No expenses yet</p>
            <% end %>
          </div>

          <%!-- Last month card --%>
          <div
            id="last-month-card"
            class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
          >
            <p class="text-xs font-medium text-base-content/60 uppercase tracking-wider">
              Last Month
            </p>
            <p class="text-xl font-bold mt-1">{format_amount(@last_month_total)}</p>
            <p class="text-xs text-base-content/40 mt-0.5">Total spent</p>
          </div>
        </div>

        <%!-- Budget panel --%>
        <div
          id="budget-panel"
          class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
        >
          <div class="flex items-center justify-between mb-3">
            <h2 class="text-sm font-semibold">Monthly Budget</h2>
            <%= if not @editing_budget do %>
              <button
                id="edit-budget-btn"
                phx-click="edit_budget"
                class="btn btn-ghost btn-xs text-xs"
              >
                Edit
              </button>
            <% end %>
          </div>

          <%= if @editing_budget do %>
            <.form
              for={@budget_form}
              id="budget-form"
              phx-submit="save_budget"
              class="space-y-3"
            >
              <.input
                field={@budget_form[:monthly_income_usd]}
                type="number"
                label="Monthly Income (USD)"
                step="0.01"
                min="0.01"
              />
              <.input
                field={@budget_form[:monthly_savings_goal_usd]}
                type="number"
                label="Savings Goal (USD)"
                step="0.01"
                min="0"
              />
              <div class="flex gap-2 pt-1">
                <button type="submit" id="save-budget-btn" class="btn btn-primary btn-sm flex-1">
                  Save
                </button>
                <button
                  type="button"
                  id="cancel-budget-btn"
                  phx-click="cancel_budget_edit"
                  class="btn btn-ghost btn-sm flex-1"
                >
                  Cancel
                </button>
              </div>
            </.form>
          <% else %>
            <%= if @budget do %>
              <div class="space-y-3">
                <div class="flex justify-between text-xs text-base-content/60">
                  <span>Spent: {format_amount(@current_month_total)}</span>
                  <span>Budget: {format_amount(@budget.safe_to_spend_usd)}</span>
                </div>

                <%!-- Progress bar --%>
                <% pct_clamped =
                  if @budget_status do
                    @budget_status.pct_used |> Decimal.min(Decimal.new(100)) |> Decimal.to_integer()
                  else
                    0
                  end %>
                <div id="budget-progress-bar" class="w-full bg-base-200 rounded-full h-3">
                  <div
                    class={[
                      "h-3 rounded-full transition-all",
                      if(@budget_status && @budget_status.over_budget,
                        do: "bg-error",
                        else: "bg-success"
                      )
                    ]}
                    style={"width: #{pct_clamped}%"}
                  >
                  </div>
                </div>

                <%!-- Status badge --%>
                <%= if @budget_status do %>
                  <div class="flex items-center gap-1.5">
                    <%= if @budget_status.over_budget do %>
                      <span
                        id="budget-status-badge"
                        class="badge badge-error badge-sm text-xs font-medium"
                      >
                        ${Decimal.abs(@budget_status.remaining)
                        |> Decimal.round(2)
                        |> Decimal.to_string()} over budget
                      </span>
                    <% else %>
                      <span
                        id="budget-status-badge"
                        class="badge badge-success badge-sm text-xs font-medium"
                      >
                        On track
                      </span>
                      <span class="text-xs text-base-content/50">
                        {format_amount(@budget_status.remaining)} remaining
                      </span>
                    <% end %>
                  </div>
                <% end %>

                <div class="grid grid-cols-2 gap-2 pt-1 text-xs text-base-content/60">
                  <div>
                    <span class="font-medium">Income:</span>
                    {format_amount(@budget.monthly_income_usd)}
                  </div>
                  <div>
                    <span class="font-medium">Savings goal:</span>
                    {format_amount(@budget.monthly_savings_goal_usd)}
                  </div>
                </div>
              </div>
            <% else %>
              <p id="no-budget-msg" class="text-sm text-base-content/40 py-2">
                No budget set for this month.
                <button phx-click="edit_budget" class="text-primary underline">Set one now</button>
              </p>
            <% end %>
          <% end %>
        </div>

        <%!-- Category breakdown --%>
        <%= if @breakdown != [] do %>
          <div
            id="category-breakdown"
            class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
          >
            <h2 class="text-sm font-semibold mb-3">Spending by Category</h2>
            <div class="space-y-2">
              <%= for item <- @breakdown do %>
                <% bar_pct =
                  if Decimal.equal?(@current_month_total, Decimal.new(0)) do
                    0
                  else
                    item.total
                    |> Decimal.div(@current_month_total)
                    |> Decimal.mult(100)
                    |> Decimal.round(0)
                    |> Decimal.to_integer()
                  end %>
                <div class="space-y-1">
                  <div class="flex justify-between items-center text-xs">
                    <span class="font-medium">
                      {item.emoji || "📦"} {item.name || "Uncategorized"}
                    </span>
                    <span class="text-base-content/60">{format_amount(item.total)}</span>
                  </div>
                  <div class="w-full bg-base-200 rounded-full h-1.5">
                    <div
                      class="bg-primary h-1.5 rounded-full transition-all"
                      style={"width: #{bar_pct}%"}
                    >
                    </div>
                  </div>
                </div>
              <% end %>
            </div>
          </div>
        <% end %>

        <%!-- Recent transactions --%>
        <div
          id="recent-transactions"
          class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
        >
          <h2 class="text-sm font-semibold mb-3">Recent Transactions</h2>
          <div id="transactions-stream" phx-update="stream" class="space-y-1">
            <div
              id="no-transactions-msg"
              class="hidden only:block py-4 text-center text-xs text-base-content/40"
            >
              No transactions yet
            </div>
            <div
              :for={{id, expense} <- @streams.recent_expenses}
              id={id}
              class="flex items-center justify-between py-2.5 border-b border-base-200 last:border-0"
            >
              <div class="flex items-center gap-2.5 min-w-0">
                <span class="text-lg flex-shrink-0">
                  {(expense.category && expense.category.emoji) || "💸"}
                </span>
                <div class="min-w-0">
                  <p class="text-sm font-medium truncate">
                    {(expense.merchant && expense.merchant.name) || "Unknown"}
                  </p>
                  <p class="text-xs text-base-content/50">
                    {(expense.logged_by && expense.logged_by.name) || "?"} · {time_ago(
                      expense.occurred_at
                    )}
                  </p>
                </div>
              </div>
              <span class="text-sm font-semibold flex-shrink-0 ml-2">
                {format_amount(expense.amount_usd)}
              </span>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
