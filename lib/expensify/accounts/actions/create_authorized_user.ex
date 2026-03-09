defmodule Expensify.Accounts.Actions.CreateAuthorizedUser do
  use Banzai

  alias Expensify.Accounts.AuthorizedUser
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :name, :string
    field :phone_number, :string
    field :role, :string
    field :is_active, :boolean, default: true
    field :user, :map
  end

  def perform(params) do
    %__MODULE__{}
    |> new(params)
    |> step(&validate_params/1)
    |> step(&insert_user/1)
    |> run()
  end

  defp validate_params(token) do
    changeset =
      AuthorizedUser.changeset(%AuthorizedUser{}, %{
        name: token.name,
        phone_number: token.phone_number,
        role: token.role,
        is_active: token.is_active
      })

    if changeset.valid? do
      {:ok, token}
    else
      {:error, changeset}
    end
  end

  defp insert_user(token) do
    changeset =
      AuthorizedUser.changeset(%AuthorizedUser{}, %{
        name: token.name,
        phone_number: token.phone_number,
        role: token.role,
        is_active: token.is_active
      })

    case Repo.insert(changeset) do
      {:ok, user} -> {:ok, %{token | user: user}}
      {:error, changeset} -> {:error, changeset}
    end
  end
end
