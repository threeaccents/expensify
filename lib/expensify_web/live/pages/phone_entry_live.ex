defmodule ExpensifyWeb.PhoneEntryLive do
  use ExpensifyWeb, :live_view

  alias Expensify.Auth
  alias ExpensifyWeb.Forms.PhoneEntryForm

  def mount(_params, _session, socket) do
    form = PhoneEntryForm.changeset(%PhoneEntryForm{}, %{}) |> to_form()
    {:ok, assign(socket, form: form, page_title: "Sign In")}
  end

  def handle_event("submit", %{"phone_entry_form" => params}, socket) do
    changeset = PhoneEntryForm.changeset(params)

    if changeset.valid? do
      phone = Ecto.Changeset.get_field(changeset, :phone_number)

      case Auth.send_otp(phone) do
        {:ok, :sent} ->
          {:noreply, push_navigate(socket, to: ~p"/login/verify?phone=#{phone}")}

        {:error, :not_authorized} ->
          {:noreply,
           socket
           |> put_flash(:error, "That number is not registered.")
           |> assign(form: to_form(changeset))}

        {:error, :rate_limited} ->
          {:noreply,
           socket
           |> put_flash(:error, "Too many requests. Try again in 15 minutes.")
           |> assign(form: to_form(changeset))}

        {:error, _reason} ->
          {:noreply,
           socket
           |> put_flash(:error, "Something went wrong. Please try again.")
           |> assign(form: to_form(changeset))}
      end
    else
      {:noreply, assign(socket, form: to_form(changeset, action: :validate))}
    end
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="min-h-screen flex items-center justify-center px-4">
        <div class="w-full max-w-sm">
          <div class="text-center mb-8">
            <h1 class="text-2xl font-bold tracking-tight">Welcome to Popoyo</h1>
            <p class="text-sm text-base-content/60 mt-2">Enter your WhatsApp number to sign in</p>
          </div>

          <div class="card bg-base-100 shadow-sm border border-base-200 rounded-2xl p-6">
            <.form for={@form} id="phone-entry-form" phx-submit="submit">
              <div class="space-y-4">
                <.input
                  field={@form[:phone_number]}
                  type="tel"
                  label="WhatsApp Phone Number"
                  placeholder="+15551234567"
                  autocomplete="tel"
                />

                <button
                  type="submit"
                  class="w-full btn btn-primary rounded-xl py-3 font-semibold text-sm transition-all hover:scale-[1.02] active:scale-[0.98]"
                >
                  Send Login Code
                </button>
              </div>
            </.form>
          </div>

          <p class="text-center text-xs text-base-content/40 mt-6">
            A 6-digit code will be sent to your WhatsApp
          </p>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
