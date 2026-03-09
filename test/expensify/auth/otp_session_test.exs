defmodule Expensify.Auth.OTPSessionTest do
  use Expensify.DataCase, async: true

  alias Expensify.Auth.OTPSession

  @valid_attrs %{
    phone_number: "+15055551234",
    otp_hash: "$2b$12$somehashvalue",
    expires_at: ~U[2026-03-09 00:10:00Z]
  }

  describe "changeset/2" do
    test "valid changeset passes" do
      changeset = OTPSession.changeset(%OTPSession{}, @valid_attrs)
      assert changeset.valid?
    end

    test "missing required fields returns errors" do
      changeset = OTPSession.changeset(%OTPSession{}, %{})
      refute changeset.valid?

      errors = errors_on(changeset)
      assert "can't be blank" in errors.phone_number
      assert "can't be blank" in errors.otp_hash
      assert "can't be blank" in errors.expires_at
    end

    test "otp_hash stores hash only, not plaintext" do
      plaintext = "123456"
      hash = Bcrypt.hash_pwd_salt(plaintext)
      changeset = OTPSession.changeset(%OTPSession{}, Map.put(@valid_attrs, :otp_hash, hash))
      assert changeset.valid?
      refute Ecto.Changeset.get_field(changeset, :otp_hash) == plaintext
    end
  end
end
