defmodule Expensify.Accounts.Actions.UpdateAuthorizedUser do
  use Banzai

  alias Expensify.Accounts.AuthorizedUser
  alias Expensify.Repo

  @primary_key false
  embedded_schema do
    field :user, :map
    field :params, :map
    field :updated_user, :map
  end

  def perform(%{user: _user, params: _params} = input) do
    %__MODULE__{}
    |> new(input)
    |> step(&validate_params/1)
    |> step(&update_user/1)
    |> run()
  end

  defp validate_params(token) do
    changeset = AuthorizedUser.changeset(token.user, token.params)

    if changeset.valid? do
      {:ok, token}
    else
      {:error, changeset}
    end
  end

  defp update_user(token) do
    changeset = AuthorizedUser.changeset(token.user, token.params)

    case Repo.update(changeset) do
      {:ok, user} -> {:ok, %{token | updated_user: user}}
      {:error, changeset} -> {:error, changeset}
    end
  end
end
