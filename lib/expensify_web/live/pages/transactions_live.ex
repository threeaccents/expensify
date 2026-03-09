defmodule ExpensifyWeb.TransactionsLive do
  use ExpensifyWeb, :live_view

  alias Expensify.Accounts
  alias Expensify.Expenses
  alias ExpensifyWeb.Forms.EditExpenseForm
  alias ExpensifyWeb.Forms.TransactionsFilterForm

  @page_size 20

  def mount(_params, session, socket) do
    case session["current_user_id"] do
      nil ->
        {:ok, push_navigate(socket, to: ~p"/login")}

      _user_id ->
        if connected?(socket) do
          Phoenix.PubSub.subscribe(Expensify.PubSub, "expenses:new")
        end

        categories = Expenses.list_categories()
        users = Accounts.list_authorized_users()
        filter_changeset = TransactionsFilterForm.changeset(%TransactionsFilterForm{}, %{})

        socket =
          socket
          |> assign(:page_title, "Transactions")
          |> assign(:page, 1)
          |> assign(:total_count, 0)
          |> assign(:total_pages, 1)
          |> assign(:editing_expense_id, nil)
          |> assign(:editing_expense, nil)
          |> assign(:edit_form, nil)
          |> assign(:filter_form, to_form(filter_changeset))
          |> assign(:filters, [])
          |> assign(:categories, categories)
          |> assign(:users, users)
          |> load_transactions([])

        {:ok, socket}
    end
  end

  def handle_event("filter", %{"transactions_filter_form" => params}, socket) do
    filters = build_filters(params)
    filter_changeset = TransactionsFilterForm.changeset(%TransactionsFilterForm{}, params)

    socket =
      socket
      |> assign(:filter_form, to_form(filter_changeset))
      |> assign(:filters, filters)
      |> assign(:page, 1)
      |> load_transactions(filters)

    {:noreply, socket}
  end

  def handle_event("edit_expense", %{"id" => id}, socket) do
    expense = Expenses.get_expense!(id)

    edit_form =
      to_form(
        EditExpenseForm.changeset(%EditExpenseForm{}, %{
          amount_usd: expense.amount_usd,
          category_id: expense.category_id
        })
      )

    socket =
      socket
      |> assign(:editing_expense_id, id)
      |> assign(:editing_expense, expense)
      |> assign(:edit_form, edit_form)
      |> stream_insert(:transactions, expense)

    {:noreply, socket}
  end

  def handle_event("cancel_edit", _params, socket) do
    expense = socket.assigns.editing_expense

    socket =
      socket
      |> assign(:editing_expense_id, nil)
      |> assign(:editing_expense, nil)
      |> assign(:edit_form, nil)

    socket =
      if expense do
        stream_insert(socket, :transactions, expense)
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_event("save_expense", %{"edit_expense_form" => params}, socket) do
    expense = socket.assigns.editing_expense

    normalized =
      Map.update(params, "category_id", nil, fn v ->
        if v == "", do: nil, else: v
      end)

    case Expenses.update_expense(expense, normalized) do
      {:ok, updated_expense} ->
        socket =
          socket
          |> put_flash(:info, "Expense updated")
          |> assign(:editing_expense_id, nil)
          |> assign(:editing_expense, nil)
          |> assign(:edit_form, nil)
          |> stream_insert(:transactions, updated_expense)

        {:noreply, socket}

      {:error, _reason} ->
        edit_form =
          to_form(
            EditExpenseForm.changeset(%EditExpenseForm{}, %{
              amount_usd: params["amount_usd"],
              category_id: params["category_id"]
            })
          )

        {:noreply, assign(socket, :edit_form, edit_form)}
    end
  end

  def handle_event("prev_page", _params, socket) do
    page = max(1, socket.assigns.page - 1)

    socket =
      socket
      |> assign(:page, page)
      |> load_transactions(socket.assigns.filters)

    {:noreply, socket}
  end

  def handle_event("next_page", _params, socket) do
    page = socket.assigns.page
    total_pages = socket.assigns.total_pages

    socket =
      if page < total_pages do
        socket
        |> assign(:page, page + 1)
        |> load_transactions(socket.assigns.filters)
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_info({:expense_logged, _expense}, socket) do
    socket =
      socket
      |> assign(:page, 1)
      |> load_transactions(socket.assigns.filters)

    {:noreply, socket}
  end

  def handle_info(_, socket) do
    {:noreply, socket}
  end

  defp load_transactions(socket, filters) do
    page = socket.assigns.page
    opts = [{:page, page}, {:page_size, @page_size} | filters]

    transactions = Expenses.list_expenses(opts)
    total_count = Expenses.count_expenses(opts)
    total_pages = max(1, ceil(total_count / @page_size))

    socket
    |> assign(:total_count, total_count)
    |> assign(:total_pages, total_pages)
    |> stream(:transactions, transactions, reset: true)
  end

  defp build_filters(params) do
    []
    |> maybe_add_filter(:start_date, Map.get(params, "start_date"))
    |> maybe_add_filter(:end_date, Map.get(params, "end_date"))
    |> maybe_add_filter(:category_id, Map.get(params, "category_id"))
    |> maybe_add_filter(:user_id, Map.get(params, "user_id"))
    |> maybe_add_filter(:source, Map.get(params, "source"))
  end

  defp maybe_add_filter(filters, _key, nil), do: filters
  defp maybe_add_filter(filters, _key, ""), do: filters
  defp maybe_add_filter(filters, key, value), do: Keyword.put(filters, key, value)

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

  defp category_options(categories) do
    [{"All categories", ""} | Enum.map(categories, &{&1.name, &1.id})]
  end

  defp user_options(users) do
    [{"All users", ""} | Enum.map(users, &{&1.name, &1.id})]
  end

  defp edit_category_options(categories) do
    [{"No category", ""} | Enum.map(categories, &{&1.name, &1.id})]
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-5">
        <%!-- Page header --%>
        <div class="flex items-center justify-between">
          <div>
            <h1 class="text-2xl font-bold tracking-tight">Transactions</h1>
            <p class="text-sm text-base-content/60 mt-0.5">{@total_count} total</p>
          </div>
          <.link navigate={~p"/"} class="btn btn-ghost btn-sm text-xs">
            ← Dashboard
          </.link>
        </div>

        <%!-- Filters --%>
        <div
          id="filters-panel"
          class="card bg-base-100 border border-base-200 rounded-2xl p-4 shadow-sm"
        >
          <h2 class="text-xs font-semibold text-base-content/60 uppercase tracking-wider mb-3">
            Filters
          </h2>
          <.form for={@filter_form} id="filter-form" phx-change="filter">
            <div class="grid grid-cols-2 gap-3">
              <.input
                field={@filter_form[:start_date]}
                type="date"
                label="From"
                class="input input-bordered input-sm w-full text-sm"
              />
              <.input
                field={@filter_form[:end_date]}
                type="date"
                label="To"
                class="input input-bordered input-sm w-full text-sm"
              />
              <.input
                field={@filter_form[:category_id]}
                type="select"
                label="Category"
                options={category_options(@categories)}
                class="select select-bordered select-sm w-full text-sm"
              />
              <.input
                field={@filter_form[:user_id]}
                type="select"
                label="User"
                options={user_options(@users)}
                class="select select-bordered select-sm w-full text-sm"
              />
              <.input
                field={@filter_form[:source]}
                type="select"
                label="Source"
                options={[
                  {"All sources", ""},
                  {"WhatsApp", "whatsapp"},
                  {"Email", "email"},
                  {"Manual", "manual"},
                  {"Recurring", "recurring"}
                ]}
                class="select select-bordered select-sm w-full col-span-2 text-sm"
              />
            </div>
          </.form>
        </div>

        <%!-- Transactions list --%>
        <div class="card bg-base-100 border border-base-200 rounded-2xl shadow-sm overflow-hidden">
          <div id="transactions-stream" phx-update="stream" class="divide-y divide-base-200">
            <div
              id="no-transactions-msg"
              class="hidden only:block py-8 text-center text-sm text-base-content/40"
            >
              No transactions found
            </div>
            <div :for={{id, expense} <- @streams.transactions} id={id}>
              <%= if @editing_expense_id == expense.id do %>
                <div class="p-4 bg-base-50">
                  <.form
                    for={@edit_form}
                    id={"edit-form-#{expense.id}"}
                    phx-submit="save_expense"
                    class="space-y-3"
                  >
                    <div class="grid grid-cols-2 gap-3">
                      <.input
                        field={@edit_form[:amount_usd]}
                        type="number"
                        step="0.01"
                        min="0.01"
                        label="Amount (USD)"
                        class="input input-bordered input-sm w-full text-sm"
                      />
                      <.input
                        field={@edit_form[:category_id]}
                        type="select"
                        label="Category"
                        options={edit_category_options(@categories)}
                        class="select select-bordered select-sm w-full text-sm"
                      />
                    </div>
                    <div class="flex gap-2">
                      <button
                        type="submit"
                        id={"save-btn-#{expense.id}"}
                        class="btn btn-primary btn-sm flex-1"
                      >
                        Save
                      </button>
                      <button
                        type="button"
                        id={"cancel-btn-#{expense.id}"}
                        phx-click="cancel_edit"
                        class="btn btn-ghost btn-sm flex-1"
                      >
                        Cancel
                      </button>
                    </div>
                  </.form>
                </div>
              <% else %>
                <div class="flex items-center justify-between px-4 py-3">
                  <div class="flex items-center gap-3 min-w-0">
                    <span class="text-lg flex-shrink-0">
                      {(expense.category && expense.category.emoji) || "💸"}
                    </span>
                    <div class="min-w-0">
                      <p class="text-sm font-medium truncate">
                        {(expense.merchant && expense.merchant.name) || "Unknown"}
                      </p>
                      <p class="text-xs text-base-content/50">
                        {(expense.category && expense.category.name) || "Uncategorized"} · {expense.source} · {time_ago(
                          expense.occurred_at
                        )}
                      </p>
                      <p class="text-xs text-base-content/40">
                        {(expense.logged_by && expense.logged_by.name) || "?"}
                      </p>
                    </div>
                  </div>
                  <div class="flex items-center gap-2 flex-shrink-0 ml-2">
                    <span class="text-sm font-semibold">{format_amount(expense.amount_usd)}</span>
                    <button
                      id={"edit-btn-#{expense.id}"}
                      phx-click="edit_expense"
                      phx-value-id={expense.id}
                      class="btn btn-ghost btn-xs text-base-content/40 hover:text-base-content"
                    >
                      Edit
                    </button>
                  </div>
                </div>
              <% end %>
            </div>
          </div>
        </div>

        <%!-- Pagination --%>
        <div class="flex items-center justify-between">
          <button
            id="prev-page-btn"
            phx-click="prev_page"
            disabled={@page <= 1}
            class="btn btn-ghost btn-sm disabled:opacity-40"
          >
            ← Prev
          </button>
          <span class="text-sm text-base-content/60">
            Page {@page} of {@total_pages}
          </span>
          <button
            id="next-page-btn"
            phx-click="next_page"
            disabled={@page >= @total_pages}
            class="btn btn-ghost btn-sm disabled:opacity-40"
          >
            Next →
          </button>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
