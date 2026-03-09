defmodule ExpensifyWeb.TwilioControllerTest do
  use ExpensifyWeb.ConnCase

  import ExpensifyTest.ContextFactory

  @auth_secret "test_auth_secret"
  @test_url "http://www.example.com/webhooks/twilio"

  setup do
    original = Application.get_env(:expensify, :twilio)

    Application.put_env(:expensify, :twilio,
      account_sid: "test_account_sid",
      auth_token: "test_auth_token",
      from_number: "+15005550006",
      auth_secret: @auth_secret
    )

    on_exit(fn ->
      if original do
        Application.put_env(:expensify, :twilio, original)
      else
        Application.delete_env(:expensify, :twilio)
      end
    end)

    :ok
  end

  defp sign_request(url, params) do
    sorted_params =
      params
      |> Enum.sort_by(fn {k, _v} -> k end)
      |> Enum.map_join("", fn {k, v} -> "#{k}#{v}" end)

    payload = url <> sorted_params

    :crypto.mac(:hmac, :sha, @auth_secret, payload)
    |> Base.encode64()
  end

  defp build_conn_with_signature(conn, params) do
    signature = sign_request(@test_url, params)

    conn
    |> put_req_header("x-twilio-signature", signature)
  end

  defp setup_gemini_mock(reply_text) do
    counter = :counters.new(1, [])

    gemini_plug = fn conn ->
      n = :counters.get(counter, 1)
      :counters.add(counter, 1, 1)

      body =
        case n do
          0 ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [
                      %{
                        "functionCall" => %{
                          "name" => "log_expense",
                          "args" => %{
                            "merchant_name" => "el tucan",
                            "amount" => 12.0,
                            "currency" => "USD"
                          }
                        }
                      }
                    ]
                  }
                }
              ]
            })

          _ ->
            Jason.encode!(%{
              "candidates" => [
                %{
                  "content" => %{
                    "role" => "model",
                    "parts" => [%{"text" => reply_text}]
                  }
                }
              ]
            })
        end

      conn
      |> Plug.Conn.put_resp_content_type("application/json")
      |> Plug.Conn.send_resp(200, body)
    end

    Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
    on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)
  end

  describe "POST /webhooks/twilio" do
    test "returns 403 when signature is invalid", %{conn: conn} do
      params = %{"From" => "whatsapp:+15005550001", "Body" => "hello"}

      conn =
        conn
        |> put_req_header("x-twilio-signature", "invalidsignature")
        |> post(~p"/webhooks/twilio", params)

      assert response(conn, 403)
    end

    test "returns 403 when signature header is missing", %{conn: conn} do
      params = %{"From" => "whatsapp:+15005550001", "Body" => "hello"}

      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 403)
    end

    test "sends rejection and returns 200 for unauthorized number", ctx do
      ctx = ctx |> put_in([:req_twilio_plug_calls], [])
      params = %{"From" => "whatsapp:+19999999999", "Body" => "hello"}

      twilio_plug = fn conn, _opts ->
        body = Jason.encode!(%{"sid" => "test_sid"})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, body)
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)

      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
    end

    test "dispatches and returns 200 for authorized user", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15005550001",
          name: "Test User",
          role: "member"
        )

      setup_gemini_mock("Logged $12.00 at el tucan")

      twilio_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "$12 lunch at El Tucan"}

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
    end

    test "end-to-end: expense logged in DB and WhatsApp reply sent", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15551111111",
          name: "Test User",
          role: "member"
        )

      setup_gemini_mock("Logged $12.00 at el tucan")

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      params = %{"From" => "whatsapp:#{ctx.user.phone_number}", "Body" => "$12 lunch at El Tucan"}

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)

      expenses = Expensify.Repo.all(Expensify.Expenses.Expense)
      assert length(expenses) == 1
      expense = List.first(expenses)
      assert Decimal.equal?(expense.amount_usd, Decimal.new("12.0"))
      assert expense.original_currency == "USD"

      assert_receive {:twilio_called, _body}
    end
  end

  describe "receipt photo OCR" do
    test "receipt image: expense logged from OCR'd data", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15551234567",
          name: "Test User",
          role: "member"
        )

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      media_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("image/jpeg")
        |> Plug.Conn.send_resp(200, "fake_image_bytes")
      end

      Application.put_env(:expensify, :req_media_plug, media_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_media_plug) end)

      counter = :counters.new(1, [])

      gemini_plug = fn conn ->
        n = :counters.get(counter, 1)
        :counters.add(counter, 1, 1)

        body =
          case n do
            0 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "text" =>
                            ~s({"merchant": "Pali", "amount": 45.50, "currency": "USD", "date": null})
                        }
                      ]
                    }
                  }
                ]
              })

            1 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "functionCall" => %{
                            "name" => "log_expense",
                            "args" => %{
                              "merchant_name" => "Pali",
                              "amount" => 45.50,
                              "currency" => "USD"
                            }
                          }
                        }
                      ]
                    }
                  }
                ]
              })

            _ ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [%{"text" => "Logged $45.50 at Pali ✓"}]
                    }
                  }
                ]
              })
          end

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, body)
      end

      Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user.phone_number}",
        "Body" => "",
        "NumMedia" => "1",
        "MediaUrl0" => "https://api.twilio.com/media/test123"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)

      expenses = Expensify.Repo.all(Expensify.Expenses.Expense)
      assert length(expenses) == 1
      expense = List.first(expenses)
      assert Decimal.equal?(expense.amount_usd, Decimal.new("45.5"))

      assert_receive {:twilio_called, _body}
    end

    test "receipt image: sends fallback when media download fails", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15551234568",
          name: "Test User",
          role: "member"
        )

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      media_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("text/plain")
        |> Plug.Conn.send_resp(404, "not found")
      end

      Application.put_env(:expensify, :req_media_plug, media_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_media_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user.phone_number}",
        "Body" => "",
        "NumMedia" => "1",
        "MediaUrl0" => "https://api.twilio.com/media/bad123"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
      assert_receive {:twilio_called, body}
      assert URI.decode_www_form(body) =~ "could not read"
    end
  end

  describe "bank transfer screenshot parsing" do
    test "bank transfer screenshot: expense logged with sender as merchant", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15557654321",
          name: "Test User",
          role: "member"
        )

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      media_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("image/jpeg")
        |> Plug.Conn.send_resp(200, "fake_transfer_image_bytes")
      end

      Application.put_env(:expensify, :req_media_plug, media_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_media_plug) end)

      counter = :counters.new(1, [])

      gemini_plug = fn conn ->
        n = :counters.get(counter, 1)
        :counters.add(counter, 1, 1)

        body =
          case n do
            0 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "text" =>
                            ~s({"type": "transfer", "sender": "Banco Lafise", "amount": 150.00, "currency": "USD", "date": "2026-03-09"})
                        }
                      ]
                    }
                  }
                ]
              })

            1 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "functionCall" => %{
                            "name" => "log_expense",
                            "args" => %{
                              "merchant_name" => "Banco Lafise",
                              "amount" => 150.00,
                              "currency" => "USD"
                            }
                          }
                        }
                      ]
                    }
                  }
                ]
              })

            _ ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [%{"text" => "Logged $150.00 transfer from Banco Lafise ✓"}]
                    }
                  }
                ]
              })
          end

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, body)
      end

      Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user.phone_number}",
        "Body" => "",
        "NumMedia" => "1",
        "MediaUrl0" => "https://api.twilio.com/media/transfer123"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)

      expenses = Expensify.Repo.all(Expensify.Expenses.Expense)
      assert length(expenses) == 1

      assert_receive {:twilio_called, _body}
    end

    test "bank transfer screenshot: sends fallback when OCR parsing fails", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15557654322",
          name: "Test User",
          role: "member"
        )

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      media_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("image/jpeg")
        |> Plug.Conn.send_resp(200, "fake_transfer_image_bytes")
      end

      Application.put_env(:expensify, :req_media_plug, media_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_media_plug) end)

      gemini_plug = fn conn ->
        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, Jason.encode!(%{"candidates" => []}))
      end

      Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user.phone_number}",
        "Body" => "",
        "NumMedia" => "1",
        "MediaUrl0" => "https://api.twilio.com/media/bad_transfer"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
      assert_receive {:twilio_called, body}
      assert URI.decode_www_form(body) =~ "could not read"
    end
  end

  describe "merchant memory" do
    test "first unknown merchant triggers clarifying question", ctx do
      ctx =
        add_authorized_user(ctx, :user,
          phone_number: "+15559990001",
          name: "Test User",
          role: "member"
        )

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      counter = :counters.new(1, [])

      gemini_plug = fn conn ->
        n = :counters.get(counter, 1)
        :counters.add(counter, 1, 1)

        body =
          case n do
            0 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "functionCall" => %{
                            "name" => "lookup_merchant",
                            "args" => %{"merchant_name" => "Brand New Place"}
                          }
                        }
                      ]
                    }
                  }
                ]
              })

            _ ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "text" =>
                            "What category is Brand New Place? Food, Groceries, Transport, Utilities, Health, Entertainment, or Other?"
                        }
                      ]
                    }
                  }
                ]
              })
          end

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, body)
      end

      Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user.phone_number}",
        "Body" => "$10 at Brand New Place"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
      assert_receive {:twilio_called, reply_body}
      assert reply_body =~ "category"
    end

    test "same merchant from any authorized user does not trigger question again", ctx do
      ctx =
        ctx
        |> add_authorized_user(:user1,
          phone_number: "+15559990002",
          name: "User One",
          role: "member"
        )
        |> add_authorized_user(:user2,
          phone_number: "+15559990003",
          name: "User Two",
          role: "member"
        )
        |> add_category(:category, name: "Food")
        |> add_merchant(:merchant, name: "known shop", category: :category)

      parent = self()

      twilio_plug = fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        send(parent, {:twilio_called, body})

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(201, Jason.encode!(%{"sid" => "test_sid"}))
      end

      Application.put_env(:expensify, :req_twilio_plug, twilio_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_twilio_plug) end)

      counter = :counters.new(1, [])

      gemini_plug = fn conn ->
        n = :counters.get(counter, 1)
        :counters.add(counter, 1, 1)

        body =
          case n do
            0 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "functionCall" => %{
                            "name" => "lookup_merchant",
                            "args" => %{"merchant_name" => "Known Shop"}
                          }
                        }
                      ]
                    }
                  }
                ]
              })

            1 ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [
                        %{
                          "functionCall" => %{
                            "name" => "log_expense",
                            "args" => %{
                              "merchant_name" => "Known Shop",
                              "amount" => 15.0,
                              "currency" => "USD"
                            }
                          }
                        }
                      ]
                    }
                  }
                ]
              })

            _ ->
              Jason.encode!(%{
                "candidates" => [
                  %{
                    "content" => %{
                      "role" => "model",
                      "parts" => [%{"text" => "Logged $15.00 at known shop ✓"}]
                    }
                  }
                ]
              })
          end

        conn
        |> Plug.Conn.put_resp_content_type("application/json")
        |> Plug.Conn.send_resp(200, body)
      end

      Application.put_env(:expensify, :req_gemini_plug, gemini_plug)
      on_exit(fn -> Application.delete_env(:expensify, :req_gemini_plug) end)

      params = %{
        "From" => "whatsapp:#{ctx.user2.phone_number}",
        "Body" => "$15 at Known Shop"
      }

      conn = build_conn_with_signature(ctx.conn, params)
      conn = post(conn, ~p"/webhooks/twilio", params)

      assert response(conn, 200)
      assert_receive {:twilio_called, reply_body}
      refute reply_body =~ "category"
      assert reply_body =~ "Logged"
    end
  end
end
