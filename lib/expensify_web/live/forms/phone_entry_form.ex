defmodule ExpensifyWeb.Forms.PhoneEntryForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :phone_number, :string
  end

  def changeset(form \\ %__MODULE__{}, params) do
    form
    |> cast(params, [:phone_number])
    |> validate_required([:phone_number])
    |> validate_format(:phone_number, ~r/^\+[1-9]\d{1,14}$/,
      message: "must be in E.164 format (e.g. +15551234567)"
    )
  end
end
