defmodule Expensify.AuthTest do
  use Expensify.DataCase, async: false

  import ExpensifyTest.ContextFactory

  alias Expensify.Auth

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

  defp stub_twilio_success do
    Req.Test.stub(:twilio_stub, fn conn ->
      Req.Test.json(conn, %{"sid" => "SM_test123", "status" => "queued"})
    end)

    Application.put_env(:expensify, :req_twilio_plug, {Req.Test, :twilio_stub})
  end

  describe "send_otp/1" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15055551234", name: "Alice", role: "member")
    end

    test "returns {:ok, :sent} for authorized phone", ctx do
      stub_twilio_success()
      assert {:ok, :sent} = Auth.send_otp(ctx.user.phone_number)
    end

    test "creates an OTP session in the DB for authorized phone", ctx do
      stub_twilio_success()
      Auth.send_otp(ctx.user.phone_number)

      sessions =
        Expensify.Repo.all(
          from s in Expensify.Auth.OTPSession,
            where: s.phone_number == ^ctx.user.phone_number
        )

      assert length(sessions) == 1
      [session] = sessions
      assert session.otp_hash != nil
      assert DateTime.compare(session.expires_at, DateTime.utc_now()) == :gt
    end

    test "returns {:error, :not_authorized} for unauthorized phone" do
      assert {:error, :not_authorized} = Auth.send_otp("+19999999999")
    end

    test "returns {:error, :invalid_phone} for invalid phone format" do
      assert {:error, :invalid_phone} = Auth.send_otp("invalid-phone")
    end

    test "returns {:error, :rate_limited} on 6th request in 15-minute window", ctx do
      stub_twilio_success()

      for _ <- 1..5 do
        Expensify.Repo.insert!(%Expensify.Auth.OTPSession{
          phone_number: ctx.user.phone_number,
          otp_hash: Bcrypt.hash_pwd_salt("123456"),
          expires_at: DateTime.add(DateTime.utc_now(), 600, :second) |> DateTime.truncate(:second)
        })
      end

      assert {:error, :rate_limited} = Auth.send_otp(ctx.user.phone_number)
    end
  end
end
