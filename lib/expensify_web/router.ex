defmodule ExpensifyWeb.Router do
  use ExpensifyWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ExpensifyWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :webhooks do
    plug :accepts, ["html", "json"]
    plug :fetch_session
  end

  scope "/", ExpensifyWeb do
    pipe_through :browser

    live "/", DashboardLive, :index
    # Transactions history page
    live "/transactions", TransactionsLive, :index

    live "/admin/users", UsersLive, :index

    live "/login", PhoneEntryLive, :index
    live "/login/verify", OTPVerifyLive, :index

    get "/session/create", SessionController, :create
  end

  scope "/webhooks", ExpensifyWeb do
    pipe_through :webhooks

    post "/twilio", TwilioController, :inbound
  end

  # Other scopes may use custom stacks.
  # scope "/api", ExpensifyWeb do
  #   pipe_through :api
  # end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:expensify, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ExpensifyWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
