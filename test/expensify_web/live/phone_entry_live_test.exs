defmodule ExpensifyWeb.PhoneEntryLiveTest do
  use ExpensifyWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import ExpensifyTest.ContextFactory

  setup do
    Application.put_env(:expensify, :twilio,
      account_sid: "test_account_sid",
      auth_token: "test_auth_token",
      from_number: "+15005550006",
      auth_secret: "test_auth_secret"
    )

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_mock})

    on_exit(fn ->
      Application.delete_env(:expensify, :req_twilio_plug)
    end)

    :ok
  end

  describe "mount" do
    test "renders phone entry form", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/login")

      assert html =~ "Sign In"
      assert html =~ "WhatsApp Phone Number"
    end
  end

  describe "submit" do
    setup ctx do
      ctx
      |> add_authorized_user(:user,
        phone_number: "+15551234567",
        name: "Test User",
        role: "member"
      )
    end

    test "valid phone transitions to verify page", %{conn: conn} do
      Req.Test.stub(:twilio_mock, fn conn ->
        Req.Test.json(conn, %{"sid" => "SM123"})
      end)

      {:ok, view, _html} = live(conn, ~p"/login")

      assert {:error, {:live_redirect, %{to: path}}} =
               view
               |> form("#phone-entry-form", phone_entry_form: %{phone_number: "+15551234567"})
               |> render_submit()

      assert path =~ "/login/verify"
      assert path =~ "phone=%2B15551234567"
    end

    test "unauthorized number shows error", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/login")

      html =
        view
        |> form("#phone-entry-form", phone_entry_form: %{phone_number: "+19999999999"})
        |> render_submit()

      assert html =~ "That number is not registered."
    end

    test "rate limited shows error", %{conn: conn, user: user} do
      now = DateTime.utc_now() |> DateTime.truncate(:second)
      expires_at = DateTime.add(now, 10 * 60, :second)

      for _ <- 1..5 do
        add_otp_session(%{}, :session,
          phone_number: user.phone_number,
          expires_at: expires_at
        )
      end

      {:ok, view, _html} = live(conn, ~p"/login")

      html =
        view
        |> form("#phone-entry-form", phone_entry_form: %{phone_number: user.phone_number})
        |> render_submit()

      assert html =~ "Too many requests"
    end
  end
end
