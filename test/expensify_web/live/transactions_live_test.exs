defmodule ExpensifyWeb.TransactionsLiveTest do
  use ExpensifyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ExpensifyTest.ContextFactory

  defp logged_in_conn(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{})
    |> put_session(:current_user_id, user.id)
  end

  describe "mount" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, role: "member")
    end

    test "redirects to login when not authenticated", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/login"}}} = live(conn, ~p"/transactions")
    end

    test "mounts and shows transactions page when authenticated", %{conn: conn, user: user} do
      conn = logged_in_conn(conn, user)
      {:ok, _view, html} = live(conn, ~p"/transactions")

      assert html =~ "Transactions"
    end
  end

  describe "filters" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, role: "member")
      |> add_category(:food_cat, name: "Food", emoji: "🍔")
      |> add_category(:transport_cat, name: "Transport", emoji: "🚗")
      |> add_merchant(:food_merchant, name: "el tucan", category: :food_cat)
      |> add_merchant(:transport_merchant, name: "uber", category: :transport_cat)
    end

    test "filters by category reduces results", ctx do
      %{
        conn: conn,
        user: user,
        food_cat: food_cat,
        food_merchant: food_merchant,
        transport_merchant: transport_merchant,
        transport_cat: transport_cat
      } =
        ctx

      conn = logged_in_conn(conn, user)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      add_expense(%{}, :food_exp,
        logged_by: user,
        merchant: food_merchant,
        category: food_cat,
        amount_usd: Decimal.new("12.00"),
        amount_original: Decimal.new("12.00"),
        original_currency: "USD",
        occurred_at: now
      )

      add_expense(%{}, :transport_exp,
        logged_by: user,
        merchant: transport_merchant,
        category: transport_cat,
        amount_usd: Decimal.new("8.00"),
        amount_original: Decimal.new("8.00"),
        original_currency: "USD",
        occurred_at: now
      )

      {:ok, view, html} = live(conn, ~p"/transactions")

      assert html =~ "el tucan"
      assert html =~ "uber"

      html =
        view
        |> form("#filter-form", transactions_filter_form: %{category_id: food_cat.id})
        |> render_change()

      assert html =~ "el tucan"
      refute html =~ "uber"
    end

    test "filters by source reduces results", ctx do
      %{
        conn: conn,
        user: user,
        food_cat: food_cat,
        food_merchant: food_merchant,
        transport_merchant: transport_merchant,
        transport_cat: transport_cat
      } =
        ctx

      conn = logged_in_conn(conn, user)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      add_expense(%{}, :whatsapp_exp,
        logged_by: user,
        merchant: food_merchant,
        category: food_cat,
        amount_usd: Decimal.new("12.00"),
        amount_original: Decimal.new("12.00"),
        original_currency: "USD",
        source: "whatsapp",
        occurred_at: now
      )

      add_expense(%{}, :manual_exp,
        logged_by: user,
        merchant: transport_merchant,
        category: transport_cat,
        amount_usd: Decimal.new("8.00"),
        amount_original: Decimal.new("8.00"),
        original_currency: "USD",
        source: "manual",
        occurred_at: now
      )

      {:ok, view, html} = live(conn, ~p"/transactions")

      assert html =~ "el tucan"
      assert html =~ "uber"

      html =
        view
        |> form("#filter-form", transactions_filter_form: %{source: "manual"})
        |> render_change()

      refute html =~ "el tucan"
      assert html =~ "uber"
    end
  end

  describe "inline edit" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, role: "member")
      |> add_category(:cat, name: "Food", emoji: "🍔")
      |> add_merchant(:merchant, name: "restaurant", category: :cat)
    end

    test "clicking edit shows the edit form", ctx do
      %{conn: conn, user: user, merchant: merchant, cat: cat} = ctx
      conn = logged_in_conn(conn, user)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      ctx =
        add_expense(ctx, :expense,
          logged_by: user,
          merchant: merchant,
          category: cat,
          amount_usd: Decimal.new("25.00"),
          amount_original: Decimal.new("25.00"),
          original_currency: "USD",
          occurred_at: now
        )

      {:ok, view, _html} = live(conn, ~p"/transactions")

      html =
        view
        |> element("#edit-btn-#{ctx.expense.id}")
        |> render_click()

      assert html =~ "edit-form-#{ctx.expense.id}"
      assert html =~ "Save"
      assert html =~ "Cancel"
    end

    test "inline edit persists updated amount and updates the row", ctx do
      %{conn: conn, user: user, merchant: merchant, cat: cat} = ctx
      conn = logged_in_conn(conn, user)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      ctx =
        add_expense(ctx, :expense,
          logged_by: user,
          merchant: merchant,
          category: cat,
          amount_usd: Decimal.new("25.00"),
          amount_original: Decimal.new("25.00"),
          original_currency: "USD",
          occurred_at: now
        )

      {:ok, view, _html} = live(conn, ~p"/transactions")

      view
      |> element("#edit-btn-#{ctx.expense.id}")
      |> render_click()

      html =
        view
        |> form("#edit-form-#{ctx.expense.id}",
          edit_expense_form: %{amount_usd: "99.99", category_id: ""}
        )
        |> render_submit()

      assert html =~ "$99.99"
      refute html =~ "$25.00"
    end

    test "cancel edit restores the row", ctx do
      %{conn: conn, user: user, merchant: merchant, cat: cat} = ctx
      conn = logged_in_conn(conn, user)
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      ctx =
        add_expense(ctx, :expense,
          logged_by: user,
          merchant: merchant,
          category: cat,
          amount_usd: Decimal.new("25.00"),
          amount_original: Decimal.new("25.00"),
          original_currency: "USD",
          occurred_at: now
        )

      {:ok, view, _html} = live(conn, ~p"/transactions")

      view
      |> element("#edit-btn-#{ctx.expense.id}")
      |> render_click()

      html =
        view
        |> element("#cancel-btn-#{ctx.expense.id}")
        |> render_click()

      assert html =~ "edit-btn-#{ctx.expense.id}"
      refute html =~ "edit-form-#{ctx.expense.id}"
    end
  end

  describe "PubSub live updates" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, role: "member")
      |> add_category(:cat, name: "Health", emoji: "💊")
      |> add_merchant(:merchant, name: "pharmacy", category: :cat)
    end

    test "new expense via PubSub updates the list", ctx do
      %{conn: conn, user: user, merchant: merchant, cat: cat} = ctx
      conn = logged_in_conn(conn, user)

      {:ok, view, _html} = live(conn, ~p"/transactions")

      now = DateTime.utc_now() |> DateTime.truncate(:second)

      expense =
        add_expense(%{}, :exp,
          logged_by: user,
          merchant: merchant,
          category: cat,
          amount_usd: Decimal.new("15.00"),
          amount_original: Decimal.new("15.00"),
          original_currency: "USD",
          occurred_at: now
        ).exp

      Phoenix.PubSub.broadcast(Expensify.PubSub, "expenses:new", {:expense_logged, expense})

      html = render(view)

      assert html =~ "pharmacy"
      assert html =~ "$15.00"
    end
  end
end
