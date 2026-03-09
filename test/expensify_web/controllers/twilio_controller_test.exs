defmodule ExpensifyWeb.TwilioControllerTest do
  use ExpensifyWeb.ConnCase

  import ExpensifyTest.ContextFactory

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

    conn
    |> put_req_header("x-twilio-signature", signature)
  end

  describe "POST /webhooks/twilio" do
    test "returns 403 when signature is invalid", %{conn: conn} do
      params = %{"From" => "whatsapp:+15005550001", "Body" => "hello"}

      conn =
        conn
        |> put_req_header("x-twilio-signature", "invalidsignature")
        |> post(~p"/webhooks/twilio", params)

      assert response(conn, 403)
    end

    test "returns 403 when signature header is missing", %{conn: conn} do
      params = %{"From" => "whatsapp:+15005550001", "Body" => "hello"}

      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 403)
    end

    test "sends rejection and returns 200 for unauthorized number", ctx do
      ctx = ctx |> put_in([:req_twilio_plug_calls], [])
      params = %{"From" => "whatsapp:+19999999999", "Body" => "hello"}

      twilio_plug = fn conn, _opts ->
        body = Jason.encode!(%{"sid" => "test_sid"})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, body)
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)

      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
    end

    test "dispatches and returns 200 for authorized user", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15005550001",
          name: "Test User",
          role: "member"
        )

      params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "$12 lunch at El Tucan"}

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
    end
  end
end
