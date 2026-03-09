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

  describe "verify_otp/2" do
    setup ctx do
      ctx
      |> add_authorized_user(:user, phone_number: "+15055559999", name: "Bob", role: "member")
    end

    defp insert_session(phone, otp_code, opts \\ []) do
      expires_offset = Keyword.get(opts, :expires_offset, 600)
      attempt_count = Keyword.get(opts, :attempt_count, 0)
      used_at = Keyword.get(opts, :used_at, nil)

      expires_at =
        DateTime.add(DateTime.utc_now(), expires_offset, :second) |> DateTime.truncate(:second)

      Expensify.Repo.insert!(%Expensify.Auth.OTPSession{
        phone_number: phone,
        otp_hash: Bcrypt.hash_pwd_salt(otp_code),
        expires_at: expires_at,
        attempt_count: attempt_count,
        used_at: used_at
      })
    end

    test "correct code returns {:ok, user}", ctx do
      insert_session(ctx.user.phone_number, "123456")
      assert {:ok, user} = Auth.verify_otp(ctx.user.phone_number, "123456")
      assert user.id == ctx.user.id
    end

    test "correct code marks the session as used", ctx do
      session = insert_session(ctx.user.phone_number, "654321")
      Auth.verify_otp(ctx.user.phone_number, "654321")

      updated = Expensify.Repo.get!(Expensify.Auth.OTPSession, session.id)
      assert updated.used_at != nil
    end

    test "wrong code returns {:error, :invalid_code}", ctx do
      insert_session(ctx.user.phone_number, "111111")
      assert {:error, :invalid_code} = Auth.verify_otp(ctx.user.phone_number, "999999")
    end

    test "wrong code increments attempt_count", ctx do
      session = insert_session(ctx.user.phone_number, "111111")
      Auth.verify_otp(ctx.user.phone_number, "999999")

      updated = Expensify.Repo.get!(Expensify.Auth.OTPSession, session.id)
      assert updated.attempt_count == 1
    end

    test "expired session returns {:error, :expired}", ctx do
      insert_session(ctx.user.phone_number, "123456", expires_offset: -60)
      assert {:error, :expired} = Auth.verify_otp(ctx.user.phone_number, "123456")
    end

    test "5 wrong attempts returns {:error, :locked}", ctx do
      insert_session(ctx.user.phone_number, "111111", attempt_count: 4)
      assert {:error, :locked} = Auth.verify_otp(ctx.user.phone_number, "999999")
    end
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
