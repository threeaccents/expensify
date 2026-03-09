defmodule ExpensifyWeb.OTPVerifyLive do
  use ExpensifyWeb, :live_view

  alias Expensify.Auth
  alias ExpensifyWeb.Forms.OTPVerifyForm

  def mount(%{"phone" => phone}, _session, socket) do
    form = OTPVerifyForm.changeset(%OTPVerifyForm{}, %{}) |> to_form()
    {:ok, assign(socket, form: form, phone: phone, page_title: "Enter Code")}
  end

  def mount(_params, _session, socket) do
    {:ok, push_navigate(socket, to: ~p"/login")}
  end

  def handle_event("submit", %{"otp_verify_form" => params}, socket) do
    changeset = OTPVerifyForm.changeset(params)

    if changeset.valid? do
      code = Ecto.Changeset.get_field(changeset, :otp_code)

      case Auth.verify_otp(socket.assigns.phone, code) do
        {:ok, user} ->
          token = Phoenix.Token.sign(ExpensifyWeb.Endpoint, "user_session", user.id)
          {:noreply, redirect(socket, to: ~p"/session/create?token=#{token}")}

        {:error, :invalid_code} ->
          {:noreply,
           socket
           |> put_flash(:error, "Invalid code. Please try again.")
           |> assign(form: to_form(changeset))}

        {:error, :expired} ->
          {:noreply,
           socket
           |> put_flash(:error, "Code has expired. Please request a new one.")
           |> assign(form: to_form(changeset))}

        {:error, :locked} ->
          {:noreply,
           socket
           |> put_flash(:error, "Too many failed attempts. Please request a new code.")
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
            <h1 class="text-2xl font-bold tracking-tight">Enter your code</h1>
            <p class="text-sm text-base-content/60 mt-2">
              We sent a 6-digit code to {@phone}
            </p>
          </div>

          <div class="card bg-base-100 shadow-sm border border-base-200 rounded-2xl p-6">
            <.form for={@form} id="otp-verify-form" phx-submit="submit">
              <div class="space-y-4">
                <.input
                  field={@form[:otp_code]}
                  type="text"
                  label="6-Digit Code"
                  placeholder="123456"
                  inputmode="numeric"
                  maxlength="6"
                  autocomplete="one-time-code"
                />

                <button
                  type="submit"
                  class="w-full btn btn-primary rounded-xl py-3 font-semibold text-sm transition-all hover:scale-[1.02] active:scale-[0.98]"
                >
                  Verify Code
                </button>
              </div>
            </.form>
          </div>

          <p class="text-center text-xs text-base-content/40 mt-6">
            Didn't receive a code?
            <.link navigate={~p"/login"} class="underline">
              Try again
            </.link>
          </p>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
