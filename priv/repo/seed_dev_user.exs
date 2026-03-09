alias Expensify.Repo
alias Expensify.Accounts.AuthorizedUser

case Repo.get_by(AuthorizedUser, phone_number: "+15551234567") do
  nil ->
    result =
      %AuthorizedUser{}
      |> AuthorizedUser.changeset(%{name: "Test User", phone_number: "+15551234567", role: "admin"})
      |> Repo.insert()

    case result do
      {:ok, user} -> IO.puts("User created: #{user.id}")
      {:error, cs} -> IO.puts("Error: #{inspect(cs.errors)}")
    end

  user ->
    IO.puts("User already exists: #{user.id}")
end
