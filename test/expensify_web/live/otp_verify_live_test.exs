defmodule ExpensifyWeb.OTPVerifyLiveTest do
  use ExpensifyWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import ExpensifyTest.ContextFactory

  setup ctx do
    ctx
    |> add_authorized_user(:user,
      phone_number: "+15551234567",
      name: "Test User",
      role: "member"
    )
  end

  describe "mount" do
    test "renders OTP code input when phone param present", %{conn: conn} do
      {:ok, _view, html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      assert html =~ "Enter your code"
      assert html =~ "6-Digit Code"
    end

    test "redirects to login when phone param missing", %{conn: conn} do
      assert {:error, {:live_redirect, %{to: "/login"}}} = live(conn, ~p"/login/verify")
    end
  end

  describe "submit" do
    setup ctx do
      otp_code = "654321"
      otp_hash = Bcrypt.hash_pwd_salt(otp_code)
      expires_at = DateTime.add(DateTime.utc_now(), 600, :second) |> DateTime.truncate(:second)

      ctx
      |> add_otp_session(:otp_session,
        phone_number: ctx.user.phone_number,
        otp_hash: otp_hash,
        expires_at: expires_at
      )
      |> Map.put(:otp_code, otp_code)
    end

    test "correct code redirects to session creation", %{conn: conn, otp_code: otp_code} do
      {:ok, view, _html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      assert {:error, {:redirect, %{to: path}}} =
               view
               |> form("#otp-verify-form", otp_verify_form: %{otp_code: otp_code})
               |> render_submit()

      assert path =~ "/session/create"
      assert path =~ "token="
    end

    test "correct code session creation sets session and redirects", %{
      conn: conn,
      otp_code: otp_code
    } do
      {:ok, view, _html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      {:error, {:redirect, %{to: path}}} =
        view
        |> form("#otp-verify-form", otp_verify_form: %{otp_code: otp_code})
        |> render_submit()

      conn = get(conn, path)
      assert redirected_to(conn) == "/"
      assert get_session(conn, :current_user_id) != nil
    end

    test "wrong code shows error message", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      html =
        view
        |> form("#otp-verify-form", otp_verify_form: %{otp_code: "000000"})
        |> render_submit()

      assert html =~ "Invalid code"
    end

    test "expired session shows error message", %{
      conn: conn,
      user: user,
      otp_session: otp_session
    } do
      alias Expensify.Repo
      alias Expensify.Auth.OTPSession

      now = DateTime.utc_now() |> DateTime.truncate(:second)

      otp_session
      |> OTPSession.changeset(%{used_at: now})
      |> Repo.update!()

      expired_at = DateTime.add(now, -600, :second)

      add_otp_session(%{}, :expired,
        phone_number: user.phone_number,
        otp_hash: Bcrypt.hash_pwd_salt("111111"),
        expires_at: expired_at
      )

      {:ok, view, _html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      html =
        view
        |> form("#otp-verify-form", otp_verify_form: %{otp_code: "111111"})
        |> render_submit()

      assert html =~ "expired"
    end

    test "locked account shows error message", %{conn: conn, otp_session: otp_session} do
      alias Expensify.Repo
      alias Expensify.Auth.OTPSession

      otp_session
      |> OTPSession.changeset(%{attempt_count: 5})
      |> Repo.update!()

      {:ok, view, _html} = live(conn, ~p"/login/verify?phone=%2B15551234567")

      html =
        view
        |> form("#otp-verify-form", otp_verify_form: %{otp_code: "000000"})
        |> render_submit()

      assert html =~ "Too many failed attempts"
    end
  end
end
