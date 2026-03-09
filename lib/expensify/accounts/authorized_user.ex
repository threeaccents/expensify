defmodule Expensify.Accounts.AuthorizedUser do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "users" do
    field :name, :string
    field :phone_number, :string
    field :role, :string
    field :is_active, :boolean, default: true

    timestamps(type: :utc_datetime)
  end

  @valid_roles ~w(admin member)

  def changeset(authorized_user, attrs) do
    authorized_user
    |> cast(attrs, [:name, :phone_number, :role, :is_active])
    |> validate_required([:name, :phone_number, :role])
    |> validate_format(:phone_number, ~r/^\+[1-9]\d{1,14}$/, message: "must be in E.164 format")
    |> validate_inclusion(:role, @valid_roles)
    |> unique_constraint(:phone_number)
  end

  def base_query do
    from u in __MODULE__, as: :authorized_user
  end

  def for_scope(query, _scope) do
    query
  end
end
