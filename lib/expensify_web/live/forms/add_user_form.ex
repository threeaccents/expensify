defmodule ExpensifyWeb.Forms.AddUserForm do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key false
  embedded_schema do
    field :name, :string
    field :phone_number, :string
    field :role, :string, default: "member"
  end

  @valid_roles ~w(admin member)

  def changeset(form, attrs) do
    form
    |> cast(attrs, [:name, :phone_number, :role])
    |> validate_required([:name, :phone_number, :role])
    |> validate_format(:phone_number, ~r/^\+[1-9]\d{1,14}$/, message: "must be in E.164 format")
    |> validate_inclusion(:role, @valid_roles)
  end
end
