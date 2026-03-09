defmodule ExpensifyWeb.DashboardLiveTest do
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
      assert {:error, {:live_redirect, %{to: "/login"}}} = live(conn, ~p"/")
    end

    test "mounts and shows dashboard when authenticated", %{conn: conn, user: user} do
      conn = logged_in_conn(conn, user)
      {:ok, _view, html} = live(conn, ~p"/")

      assert html =~ "Dashboard"
      assert html =~ "This Month"
    end

    test "shows correct monthly total", %{conn: conn, user: user} do
      conn = logged_in_conn(conn, user)

      ctx =
        %{}
        |> add_category(:cat, name: "Food", emoji: "🍔")
        |> add_merchant(:merchant, category: :cat)

      %{merchant: merchant, cat: cat} = ctx

      now = DateTime.utc_now() |> DateTime.truncate(:second)

      add_expense(%{}, :exp1,
        logged_by: user,
        merchant: merchant,
        category: cat,
        amount_usd: Decimal.new("25.00"),
        amount_original: Decimal.new("25.00"),
        original_currency: "USD",
        occurred_at: now
      )

      add_expense(%{}, :exp2,
        logged_by: user,
        merchant: merchant,
        category: cat,
        amount_usd: Decimal.new("15.50"),
        amount_original: Decimal.new("15.50"),
        original_currency: "USD",
        occurred_at: now
      )

      {:ok, _view, html} = live(conn, ~p"/")

      assert html =~ "$40.50"
    end

    test "shows recent transactions in the stream", %{conn: conn, user: user} do
      conn = logged_in_conn(conn, user)

      ctx =
        %{}
        |> add_category(:cat, name: "Transport", emoji: "🚗")
        |> add_merchant(:merchant, name: "uber", category: :cat)

      %{merchant: merchant, cat: cat} = ctx
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      add_expense(%{}, :exp,
        logged_by: user,
        merchant: merchant,
        category: cat,
        amount_usd: Decimal.new("8.00"),
        amount_original: Decimal.new("8.00"),
        original_currency: "USD",
        occurred_at: now
      )

      {:ok, _view, html} = live(conn, ~p"/")

      assert html =~ "uber"
      assert html =~ "$8.00"
    end
  end

  describe "PubSub live updates" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, role: "member")
    end

    test "new expense via PubSub updates the dashboard totals", %{conn: conn, user: user} do
      conn = logged_in_conn(conn, user)
      {:ok, view, _html} = live(conn, ~p"/")

      ctx =
        %{}
        |> add_category(:cat, name: "Health", emoji: "💊")
        |> add_merchant(:merchant, name: "pharmacy", category: :cat)

      %{merchant: merchant, cat: cat} = ctx
      now = DateTime.utc_now() |> DateTime.truncate(:second)

      expense =
        add_expense(%{}, :exp,
          logged_by: user,
          merchant: merchant,
          category: cat,
          amount_usd: Decimal.new("12.00"),
          amount_original: Decimal.new("12.00"),
          original_currency: "USD",
          occurred_at: now
        ).exp

      Phoenix.PubSub.broadcast(Expensify.PubSub, "expenses:new", {:expense_logged, expense})

      html = render(view)

      assert html =~ "$12.00"
      assert html =~ "pharmacy"
    end
  end
end
