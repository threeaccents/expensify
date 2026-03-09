defmodule ExpensifyWeb.Forms.OTPVerifyForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :otp_code, :string
  end

  def changeset(form \\ %__MODULE__{}, params) do
    form
    |> cast(params, [:otp_code])
    |> validate_required([:otp_code])
    |> validate_format(:otp_code, ~r/^\d{6}$/, message: "must be a 6-digit number")
  end
end
