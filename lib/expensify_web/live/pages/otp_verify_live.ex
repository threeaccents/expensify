defmodule ExpensifyWeb.OTPVerifyLive do
  use ExpensifyWeb, :live_view

  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div>OTP Verify</div>
    </Layouts.app>
    """
  end
end
