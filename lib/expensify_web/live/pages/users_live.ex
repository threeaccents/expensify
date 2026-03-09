defmodule ExpensifyWeb.UsersLive do
  use ExpensifyWeb, :live_view

  alias Expensify.Accounts
  alias ExpensifyWeb.Forms.AddUserForm

  def mount(_params, session, socket) do
    case session["current_user_id"] do
      nil ->
        {:ok, push_navigate(socket, to: ~p"/login")}

      user_id ->
        case Accounts.get_authorized_user_by_id(user_id) do
          {:ok, current_user} when current_user.role == "admin" ->
            users = Accounts.list_authorized_users()
            form = to_form(AddUserForm.changeset(%AddUserForm{}, %{}))

            socket =
              socket
              |> assign(:page_title, "Users")
              |> assign(:current_user, current_user)
              |> assign(:add_form, form)
              |> stream(:users, users)

            {:ok, socket}

          _ ->
            {:ok, push_navigate(socket, to: ~p"/")}
        end
    end
  end

  def handle_event("add_user", %{"add_user_form" => params}, socket) do
    changeset = AddUserForm.changeset(%AddUserForm{}, params)

    if changeset.valid? do
      create_params = %{
        name: Ecto.Changeset.get_field(changeset, :name),
        phone_number: Ecto.Changeset.get_field(changeset, :phone_number),
        role: Ecto.Changeset.get_field(changeset, :role)
      }

      case Accounts.create_authorized_user(create_params) do
        {:ok, user} ->
          form = to_form(AddUserForm.changeset(%AddUserForm{}, %{}))

          socket =
            socket
            |> put_flash(:info, "User added successfully")
            |> assign(:add_form, form)
            |> stream_insert(:users, user)

          {:noreply, socket}

        {:error, _reason} ->
          {:noreply, put_flash(socket, :error, "Failed to add user")}
      end
    else
      {:noreply, assign(socket, :add_form, to_form(changeset))}
    end
  end

  def handle_event("toggle_active", %{"id" => id}, socket) do
    users = Accounts.list_authorized_users()
    user = Enum.find(users, &(&1.id == id))

    if user do
      case Accounts.update_authorized_user(user, %{is_active: !user.is_active}) do
        {:ok, updated_user} ->
          {:noreply, stream_insert(socket, :users, updated_user)}

        {:error, _} ->
          {:noreply, put_flash(socket, :error, "Failed to update user")}
      end
    else
      {:noreply, socket}
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="space-y-6">
        <%!-- Page header --%>
        <div class="flex items-center justify-between">
          <div>
            <h1 class="text-2xl font-bold tracking-tight">Users</h1>
            <p class="text-sm text-base-content/60 mt-0.5">Manage authorized users</p>
          </div>
          <.link navigate={~p"/"} class="btn btn-ghost btn-sm text-xs">
            ← Dashboard
          </.link>
        </div>

        <%!-- Add user form --%>
        <div
          id="add-user-panel"
          class="card bg-base-100 border border-base-200 rounded-2xl p-5 shadow-sm"
        >
          <h2 class="text-sm font-semibold mb-4">Add User</h2>
          <.form for={@add_form} id="add-user-form" phx-submit="add_user" class="space-y-4">
            <div class="grid grid-cols-1 gap-3 sm:grid-cols-3">
              <.input
                field={@add_form[:name]}
                type="text"
                label="Name"
                placeholder="Jane Doe"
                class="input input-bordered input-sm w-full text-sm"
              />
              <.input
                field={@add_form[:phone_number]}
                type="text"
                label="Phone (E.164)"
                placeholder="+15055551234"
                class="input input-bordered input-sm w-full text-sm"
              />
              <.input
                field={@add_form[:role]}
                type="select"
                label="Role"
                options={[{"Member", "member"}, {"Admin", "admin"}]}
                class="select select-bordered select-sm w-full text-sm"
              />
            </div>
            <button id="add-user-btn" type="submit" class="btn btn-primary btn-sm">
              Add User
            </button>
          </.form>
        </div>

        <%!-- Users list --%>
        <div class="card bg-base-100 border border-base-200 rounded-2xl shadow-sm overflow-hidden">
          <div id="users-stream" phx-update="stream" class="divide-y divide-base-200">
            <div
              id="no-users-msg"
              class="hidden only:block py-8 text-center text-sm text-base-content/40"
            >
              No users yet
            </div>
            <div
              :for={{id, user} <- @streams.users}
              id={id}
              class="flex items-center justify-between px-5 py-4"
            >
              <div class="min-w-0">
                <p class="text-sm font-semibold">{user.name}</p>
                <p class="text-xs text-base-content/60 mt-0.5">{user.phone_number}</p>
                <div class="flex items-center gap-2 mt-1">
                  <span class={[
                    "inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium",
                    user.role == "admin" && "bg-primary/10 text-primary",
                    user.role != "admin" && "bg-base-200 text-base-content/60"
                  ]}>
                    {user.role}
                  </span>
                  <span class={[
                    "inline-flex items-center rounded-full px-2 py-0.5 text-xs font-medium",
                    user.is_active && "bg-success/10 text-success",
                    !user.is_active && "bg-error/10 text-error"
                  ]}>
                    {if user.is_active, do: "Active", else: "Inactive"}
                  </span>
                </div>
              </div>
              <button
                id={"toggle-btn-#{user.id}"}
                phx-click="toggle_active"
                phx-value-id={user.id}
                class={[
                  "btn btn-sm",
                  user.is_active && "btn-ghost text-error",
                  !user.is_active && "btn-ghost text-success"
                ]}
              >
                {if user.is_active, do: "Deactivate", else: "Reactivate"}
              </button>
            </div>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
