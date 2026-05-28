defmodule ExAws.Operation.JSONTest do
  use ExUnit.Case, async: false
  alias ExAws.JSON.JSX
  import Mox

  setup do
    config =
      ExAws.Config.new(:kinesis,
        http_client: ExAws.Request.HttpMock,
        json_codec: JSX,
        access_key_id: "AKIAIOSFODNN7EXAMPLE",
        secret_access_key: "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY",
        region: "us-east-1",
        retries: [
          max_attempts: 1,
          base_backoff_in_ms: 1,
          max_backoff_in_ms: 1
        ]
      )

    {:ok, config: config}
  end

  describe "x-amz-content-sha256 header" do
    test "for an empty default map body, equals sha256(\"{}\")", %{config: config} do
      expect_capture(self())

      op = %ExAws.Operation.JSON{service: :kinesis, http_method: :post, data: %{}}
      _ = ExAws.Operation.perform(op, config)

      assert_received {:captured, _method, _url, body, headers, _opts}
      assert body == "{}"
      assert lookup(headers, "x-amz-content-sha256") == ExAws.Auth.Utils.hash_sha256("{}")
    end

    test "for a non-empty map body, equals sha256(JSON-encoded body)", %{config: config} do
      expect_capture(self())

      payload = %{"StreamName" => "my-stream", "Data" => "hello"}
      op = %ExAws.Operation.JSON{service: :kinesis, http_method: :post, data: payload}
      _ = ExAws.Operation.perform(op, config)

      assert_received {:captured, _method, _url, body, headers, _opts}
      assert {:ok, ^payload} = JSX.decode(body)
      assert lookup(headers, "x-amz-content-sha256") == ExAws.Auth.Utils.hash_sha256(body)
    end

    test "for a binary body, equals sha256(binary) verbatim", %{config: config} do
      expect_capture(self())

      raw = ~s({"already":"encoded"})
      op = %ExAws.Operation.JSON{service: :kinesis, http_method: :post, data: raw}
      _ = ExAws.Operation.perform(op, config)

      assert_received {:captured, _method, _url, body, headers, _opts}
      assert body == raw
      assert lookup(headers, "x-amz-content-sha256") == ExAws.Auth.Utils.hash_sha256(raw)
    end

    test "for the legacy `data: []` shim, equals sha256(\"{}\")", %{config: config} do
      expect_capture(self())

      op = %ExAws.Operation.JSON{service: :kinesis, http_method: :post, data: []}
      _ = ExAws.Operation.perform(op, config)

      assert_received {:captured, _method, _url, body, headers, _opts}
      assert body == "{}"
      assert lookup(headers, "x-amz-content-sha256") == ExAws.Auth.Utils.hash_sha256("{}")
    end

    test "is never the literal empty string (regression: pre-2026 behaviour)",
         %{config: config} do
      expect_capture(self())

      op = %ExAws.Operation.JSON{service: :kinesis, http_method: :post, data: %{}}
      _ = ExAws.Operation.perform(op, config)

      assert_received {:captured, _method, _url, _body, headers, _opts}
      refute lookup(headers, "x-amz-content-sha256") == ""
    end
  end

  defp expect_capture(test_pid) do
    expect(ExAws.Request.HttpMock, :request, fn method, url, body, headers, opts ->
      send(test_pid, {:captured, method, url, body, headers, opts})
      {:ok, %{status_code: 200, body: "{}", headers: []}}
    end)
  end

  defp lookup(headers, name) do
    case Enum.find(headers, fn {k, _} -> String.downcase(to_string(k)) == name end) do
      {_, v} -> v
      nil -> nil
    end
  end
end
