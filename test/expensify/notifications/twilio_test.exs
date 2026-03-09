defmodule Expensify.Notifications.TwilioTest do
  use ExUnit.Case, async: false

  alias Expensify.Notifications.Twilio

  setup do
    Application.put_env(:expensify, :twilio,
      account_sid: "AC_test_sid",
      auth_token: "test_token",
      from_number: "+15550000000"
    )

    on_exit(fn ->
      Application.delete_env(:expensify, :twilio)
      Application.delete_env(:expensify, :req_twilio_plug)
    end)

    :ok
  end

  test "send_whatsapp returns {:ok, message_sid} on success" do
    Req.Test.stub(:twilio_stub, fn conn ->
      assert conn.method == "POST"
      assert String.contains?(conn.request_path, "AC_test_sid")

      {:ok, body, conn} = Plug.Conn.read_body(conn)
      assert body =~ "whatsapp%3A%2B15551234567" or body =~ "whatsapp%3A%2B15551234567"

      Req.Test.json(conn, %{"sid" => "SM_abc123", "status" => "queued"})
    end)

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_stub})

    assert {:ok, "SM_abc123"} = Twilio.send_whatsapp("+15551234567", "Hello!")
  end

  test "send_whatsapp returns {:error, reason} on API error" do
    Req.Test.stub(:twilio_stub, fn conn ->
      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(400, Jason.encode!(%{"message" => "Invalid phone number"}))
    end)

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_stub})

    assert {:error, "Invalid phone number"} = Twilio.send_whatsapp("+1invalid", "Hello!")
  end

  test "send_whatsapp sends correct form fields" do
    Req.Test.stub(:twilio_stub, fn conn ->
      {:ok, body, conn} = Plug.Conn.read_body(conn)

      assert body =~ "From=whatsapp"
      assert body =~ "To=whatsapp"
      assert body =~ "Body=Test+message" or body =~ "Body=Test%20message"

      Req.Test.json(conn, %{"sid" => "SM_xyz", "status" => "queued"})
    end)

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_stub})

    assert {:ok, "SM_xyz"} = Twilio.send_whatsapp("+15559876543", "Test message")
  end
end
