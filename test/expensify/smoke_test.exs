defmodule Expensify.SmokeTest do
  use ExpensifyWeb.ConnCase, async: false

  import Ecto.Query
  import Phoenix.LiveViewTest
  import ExpensifyTest.ContextFactory

  alias Expensify.Auth
  alias Expensify.Auth.OTPSession
  alias Expensify.Expenses.Expense
  alias Expensify.Repo

  @auth_secret "test_auth_secret"
  @test_url "http://www.example.com/webhooks/twilio"

  setup do
    original = Application.get_env(:expensify, :twilio)

    Application.put_env(:expensify, :twilio,
      account_sid: "test_account_sid",
      auth_token: "test_auth_token",
      from_number: "+15005550006",
      auth_secret: @auth_secret
    )

    on_exit(fn ->
      if original do
        Application.put_env(:expensify, :twilio, original)
      else
        Application.delete_env(:expensify, :twilio)
      end

      Application.delete_env(:expensify, :req_twilio_plug)
      Application.delete_env(:expensify, :req_gemini_plug)
    end)

    :ok
  end

  defp sign_request(url, params) do
    sorted_params =
      params
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> Enum.map_join("", fn {k, v} -> "#{k}#{v}" end)

    payload = url <> sorted_params

    :crypto.mac(:hmac, :sha, @auth_secret, payload)
    |> Base.encode64()
  end

  defp build_conn_with_signature(conn, params) do
    signature = sign_request(@test_url, params)
    put_req_header(conn, "x-twilio-signature", signature)
  end

  defp stub_twilio(parent_pid) do
    twilio_plug = fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      send(parent_pid, {:twilio_called, body})

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
    end

    Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
  end

  defp stub_twilio_req do
    Req.Test.stub(:smoke_twilio_stub, fn conn ->
      Req.Test.json(conn, %{"sid" => "SM_smoke_123", "status" => "queued"})
    end)

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :smoke_twilio_stub})
  end

  defp stub_gemini_log_expense(merchant, amount, currency, reply) do
    counter = :counters.new(1, [])

    gemini_plug = fn conn ->
      n = :counters.get(counter, 1)
      :counters.add(counter, 1, 1)

      body =
        case n do
          0 ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [
                      %{
                        "functionCall" => %{
                          "name" => "log_expense",
                          "args" => %{
                            "merchant_name" => merchant,
                            "amount" => amount,
                            "currency" => currency
                          }
                        }
                      }
                    ]
                  }
                }
              ]
            })

          _ ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [%{"text" => reply}]
                  }
                }
              ]
            })
        end

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, body)
    end

    Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
  end

  defp stub_gemini_known_merchant(merchant, amount, reply) do
    counter = :counters.new(1, [])

    gemini_plug = fn conn ->
      n = :counters.get(counter, 1)
      :counters.add(counter, 1, 1)

      body =
        case n do
          0 ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [
                      %{
                        "functionCall" => %{
                          "name" => "lookup_merchant",
                          "args" => %{"merchant_name" => merchant}
                        }
                      }
                    ]
                  }
                }
              ]
            })

          1 ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [
                      %{
                        "functionCall" => %{
                          "name" => "log_expense",
                          "args" => %{
                            "merchant_name" => merchant,
                            "amount" => amount,
                            "currency" => "USD"
                          }
                        }
                      }
                    ]
                  }
                }
              ]
            })

          _ ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [%{"text" => reply}]
                  }
                }
              ]
            })
        end

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, body)
    end

    Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
  end

  defp logged_in_conn(conn, user) do
    conn
    |> Plug.Test.init_test_session(%{})
    |> put_session(:current_user_id, user.id)
  end

  # -------------------------------------------------------
  # Smoke Test 1: Text expense via Twilio webhook creates
  # a DB row and sends a WhatsApp reply
  # -------------------------------------------------------
  test "1. POST text expense creates DB row and sends WhatsApp reply", ctx do
    ctx =
      add_authorized_user(ctx, :user,
        phone_number: "+15550000101",
        name: "Test User",
        role: "member"
      )

    stub_gemini_log_expense("el tucan", 12.0, "USD", "Logged $12.00 at el tucan ✓")
    stub_twilio(self())

    params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "$12 lunch at El Tucan"}

    conn = build_conn_with_signature(ctx.conn, params)
    conn = post(conn, ~p"/webhooks/twilio", params)

    assert response(conn, 200)

    expenses = Repo.all(Expense)
    assert length(expenses) == 1
    expense = List.first(expenses)
    assert Decimal.equal?(expense.amount_usd, Decimal.new("12.0"))
    assert expense.original_currency == "USD"

    assert_receive {:twilio_called, _body}
  end

  # -------------------------------------------------------
  # Smoke Test 2: Same merchant second time does NOT
  # trigger a clarifying question
  # -------------------------------------------------------
  test "2. same merchant second time sends no clarifying question", ctx do
    ctx =
      ctx
      |> add_authorized_user(:user, phone_number: "+15550000102", name: "User", role: "member")
      |> add_category(:category, name: "Food")
      |> add_merchant(:merchant, name: "known cafe", category: :category)

    stub_gemini_known_merchant("Known Cafe", 8.0, "Logged $8.00 at known cafe ✓")
    stub_twilio(self())

    params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "$8 coffee at Known Cafe"}

    conn = build_conn_with_signature(ctx.conn, params)
    conn = post(conn, ~p"/webhooks/twilio", params)

    assert response(conn, 200)
    assert_receive {:twilio_called, reply_body}
    refute reply_body =~ "category"
    assert reply_body =~ "Logged"
  end

  # -------------------------------------------------------
  # Smoke Test 3: NIO amount is converted to USD and stored
  # -------------------------------------------------------
  test "3. NIO amount is converted to USD and stored correctly", ctx do
    ctx =
      add_authorized_user(ctx, :user,
        phone_number: "+15550000103",
        name: "Test User",
        role: "member"
      )

    add_exchange_rate(%{}, :rate,
      from_currency: "NIO",
      to_currency: "USD",
      rate: Decimal.new("0.027"),
      fetched_at: DateTime.utc_now() |> DateTime.truncate(:second)
    )

    stub_gemini_log_expense(
      "mercado",
      500.0,
      "NIO",
      "Logged NIO 500.00 = $13.50 USD at mercado ✓"
    )

    stub_twilio(self())

    params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "C$500 at mercado"}

    conn = build_conn_with_signature(ctx.conn, params)
    conn = post(conn, ~p"/webhooks/twilio", params)

    assert response(conn, 200)

    expenses = Repo.all(Expense)
    assert length(expenses) == 1
    expense = List.first(expenses)
    assert expense.original_currency == "NIO"
    expected_usd = Decimal.mult(Decimal.new("500"), Decimal.new("0.027"))
    assert Decimal.equal?(expense.amount_usd, expected_usd)

    assert_receive {:twilio_called, _body}
  end

  # -------------------------------------------------------
  # Smoke Test 4: Request OTP creates OTP session in DB
  # -------------------------------------------------------
  test "4. requesting OTP for authorized phone creates session in DB", ctx do
    ctx =
      add_authorized_user(ctx, :user, phone_number: "+15550000104", name: "Alice", role: "member")

    stub_twilio_req()

    assert {:ok, :sent} = Auth.send_otp(ctx.user.phone_number)

    sessions =
      Repo.all(
        from s in OTPSession,
          where: s.phone_number == ^ctx.user.phone_number
      )

    assert length(sessions) == 1
    [session] = sessions
    assert session.otp_hash != nil
    assert DateTime.compare(session.expires_at, DateTime.utc_now()) == :gt
  end

  # -------------------------------------------------------
  # Smoke Test 5: Submitting correct OTP sets session cookie
  # -------------------------------------------------------
  test "5. submitting correct OTP sets session cookie and redirects to /", ctx do
    ctx =
      add_authorized_user(ctx, :user, phone_number: "+15550000105", name: "Bob", role: "member")

    otp_code = "789012"
    otp_hash = Bcrypt.hash_pwd_salt(otp_code)
    expires_at = DateTime.add(DateTime.utc_now(), 600, :second) |> DateTime.truncate(:second)

    ctx =
      add_otp_session(ctx, :otp_session,
        phone_number: ctx.user.phone_number,
        otp_hash: otp_hash,
        expires_at: expires_at
      )

    {:ok, view, _html} = live(ctx.conn, "/login/verify?phone=%2B15550000105")

    {:error, {:redirect, %{to: path}}} =
      view
      |> form("#otp-verify-form", otp_verify_form: %{otp_code: otp_code})
      |> render_submit()

    assert path =~ "/session/create"
    assert path =~ "token="

    conn = get(ctx.conn, path)
    assert redirected_to(conn) == "/"
    assert get_session(conn, :current_user_id) != nil
  end

  # -------------------------------------------------------
  # Smoke Test 6: DashboardLive shows current month total
  # matching DB sum
  # -------------------------------------------------------
  test "6. DashboardLive current month total matches DB sum", ctx do
    ctx =
      ctx
      |> add_authorized_user(:user, role: "member")
      |> add_category(:cat, name: "Food", emoji: "🍔")
      |> add_merchant(:merchant, category: :cat)

    now = DateTime.utc_now() |> DateTime.truncate(:second)

    add_expense(%{}, :e1,
      logged_by: ctx.user,
      merchant: ctx.merchant,
      category: ctx.cat,
      amount_usd: Decimal.new("30.00"),
      amount_original: Decimal.new("30.00"),
      original_currency: "USD",
      occurred_at: now
    )

    add_expense(%{}, :e2,
      logged_by: ctx.user,
      merchant: ctx.merchant,
      category: ctx.cat,
      amount_usd: Decimal.new("20.50"),
      amount_original: Decimal.new("20.50"),
      original_currency: "USD",
      occurred_at: now
    )

    conn = logged_in_conn(ctx.conn, ctx.user)
    {:ok, _view, html} = live(conn, ~p"/")

    assert html =~ "$50.50"
  end

  # -------------------------------------------------------
  # Smoke Test 7: Updating budget via BudgetComponent
  # reflects new safe_to_spend in progress bar
  # -------------------------------------------------------
  test "7. updating budget via BudgetComponent reflects new safe_to_spend in progress bar", ctx do
    ctx = add_authorized_user(ctx, :user, role: "member")

    conn = logged_in_conn(ctx.conn, ctx.user)
    {:ok, view, _html} = live(conn, ~p"/")

    view
    |> element("#edit-budget-btn")
    |> render_click()

    assert has_element?(view, "#budget-form")

    view
    |> form("#budget-form", %{
      "budget_form" => %{
        "monthly_income_usd" => "3000",
        "monthly_savings_goal_usd" => "600"
      }
    })
    |> render_submit()

    html = render(view)

    assert html =~ "$2400.00"
    assert html =~ "On track"
  end
end
