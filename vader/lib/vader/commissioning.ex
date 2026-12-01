defmodule Vader.Commissioning do
  import Ecto.Query
  alias Vader.Commissioning.{LaneCheck, Report}
  alias Vader.{Machines, Repo}

  def record(params) when is_map(params) do
    Repo.transaction(fn ->
      machine = ensure_machine(params)
      lock_machine(machine)
      record_report(machine, open_draft(machine.id), params)
    end)
  end

  def record_inventory(%{"inventory" => inventory} = params) when is_map(inventory) do
    Repo.transaction(fn ->
      machine = ensure_machine(params)
      lock_machine(machine)

      case open_draft(machine.id) do
        nil ->
          record_report(machine, nil, Map.drop(params, ["checks", "finalize"]))

        draft ->
          case draft |> Report.changeset(%{inventory: normalize_inventory(inventory)}) |> Repo.update() do
            {:ok, report} -> Repo.preload(report, [:machine, :checks])
            {:error, changeset} -> Repo.rollback(changeset)
          end
      end
    end)
  end

  def record_inventory(_params), do: {:error, "inventory is required"}

  defp lock_machine(machine) do
    Repo.one!(from m in Machines.Machine, where: m.id == ^machine.id, select: m.id, lock: "FOR UPDATE")
  end

  defp record_report(machine, draft, params) do
    checks = normalize_checks(params["checks"])

    if checks == :too_many do
      Repo.rollback("Too many lanes")
    end

    finalize = params["finalize"] in [true, "true"]

    attrs = %{
      machine_id: machine.id,
      board: board(params["board"]),
      serial_device: text(params["serial_device"]),
      baud: int(params["baud"], 9600),
      rows: int(params["rows"]),
      coils: int(params["coils"]),
      simulate: params["simulate"] in [true, "true", 1],
      payment_lane: int(params["payment_lane"]),
      payment_reference: text(params["payment_reference"]),
      payment_status: text(params["payment_status"]),
      status: if(finalize, do: "saved", else: "draft")
    }

    attrs =
      if Map.has_key?(params, "inventory") do
        Map.put(attrs, :inventory, normalize_inventory(params["inventory"]))
      else
        attrs
      end

    report =
      case draft do
        nil ->
          case %Report{} |> Report.changeset(attrs) |> Repo.insert() do
            {:ok, report} -> report
            {:error, changeset} -> Repo.rollback(changeset)
          end

        draft ->
          case draft |> Report.changeset(attrs) |> Repo.update() do
            {:ok, report} ->
              Repo.delete_all(from c in LaneCheck, where: c.report_id == ^report.id)
              report

            {:error, changeset} ->
              Repo.rollback(changeset)
          end
      end

    Enum.each(checks, fn check ->
      %LaneCheck{}
      |> LaneCheck.changeset(Map.put(check, :report_id, report.id))
      |> Repo.insert!()
    end)

    Repo.preload(report, [:machine, :checks], force: true)
  end

  defp open_draft(machine_id) do
    Repo.one(
      from r in Report,
        where: r.machine_id == ^machine_id and r.status == "draft",
        order_by: [desc: r.id],
        limit: 1
    )
  end

  def latest(limit \\ 20) do
    Repo.all(
      from r in Report,
        order_by: [desc: r.inserted_at],
        limit: ^limit,
        preload: [:machine, :checks]
    )
  end

  def json(%Report{} = report) do
    checks = Enum.sort_by(report.checks, & &1.lane)

    %{
      id: report.id,
      machine_no: machine_no(report),
      board: report.board,
      serial_device: report.serial_device,
      baud: report.baud,
      rows: report.rows,
      coils: report.coils,
      simulate: report.simulate,
      payment_lane: report.payment_lane,
      payment_reference: report.payment_reference,
      payment_status: report.payment_status,
      status: report.status,
      turned: Enum.count(checks, &(&1.result == "turned")),
      stuck: Enum.count(checks, &(&1.result == "stuck")),
      empty: Enum.count(checks, &(&1.result == "empty")),
      untested: Enum.count(checks, &(&1.result == "untested")),
      checks:
        Enum.map(checks, fn check ->
          %{
            lane: check.lane,
            row: check.row,
            coil: check.coil,
            result: check.result,
            detail: check.detail
          }
        end),
      inventory: report.inventory || %{},
      inserted_at: report.inserted_at,
      updated_at: report.updated_at
    }
  end

  defp normalize_inventory(raw) when is_map(raw) do
    %{
      "ports" => normalize_ports(raw["ports"]),
      "usb" => normalize_usb(raw["usb"]),
      "links" => normalize_links(raw["links"]),
      "door_closed" => flag(raw["door_closed"]),
      "door_locked" => flag(raw["door_locked"]),
      "switches" => normalize_switches(raw["switches"])
    }
  end

  defp normalize_inventory(_), do: empty_inventory()

  defp empty_inventory do
    %{"ports" => [], "usb" => [], "links" => [], "door_closed" => nil, "door_locked" => nil, "switches" => []}
  end

  defp normalize_ports(rows) when is_list(rows) do
    rows
    |> Enum.take(64)
    |> Enum.map(fn
      %{"path" => path, "present" => present} when is_binary(path) ->
        cleaned = String.trim(path)

        if Regex.match?(~r/^\/dev\/tty(?:S|USB|ACM|AMA)[0-9]+$/, cleaned) do
          %{"path" => cleaned, "present" => present in [true, "true"]}
        end

      _ ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp normalize_ports(_), do: []

  defp normalize_usb(rows) when is_list(rows) do
    rows
    |> Enum.take(32)
    |> Enum.map(fn
      row when is_map(row) ->
        %{
          "name" => plain(row["name"], 64),
          "vendor_id" => hex_id(row["vendor_id"]),
          "product_id" => hex_id(row["product_id"]),
          "product" => plain(row["product"], 80),
          "manufacturer" => plain(row["manufacturer"], 80)
        }

      _ ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
    |> Enum.reject(fn row -> row["name"] == "" and row["product"] == "" and row["manufacturer"] == "" end)
  end

  defp normalize_usb(_), do: []

  defp normalize_links(rows) when is_list(rows) do
    rows
    |> Enum.take(8)
    |> Enum.map(fn
      %{"transport" => transport, "up" => up, "name" => name} when is_binary(transport) ->
        kind = String.trim(transport)

        if kind in ["ethernet", "wifi", "cellular"] do
          %{"transport" => kind, "up" => up in [true, "true"], "name" => interface_name(name)}
        end

      _ ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp normalize_links(_), do: []

  defp normalize_switches(rows) when is_list(rows) do
    rows
    |> Enum.take(40)
    |> Enum.map(fn
      %{"name" => name, "state" => state} when is_binary(name) ->
        cleaned = String.trim(name)

        if Regex.match?(~r/^[A-Za-z0-9_.:-]{1,40}$/, cleaned) do
          %{"name" => cleaned, "state" => plain(state, 16)}
        end

      _ ->
        nil
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp normalize_switches(_), do: []

  defp interface_name(name) when is_binary(name) do
    cleaned = String.trim(name)
    if Regex.match?(~r/^[A-Za-z0-9_.:-]{1,32}$/, cleaned), do: cleaned, else: ""
  end

  defp interface_name(_), do: ""

  defp hex_id(value) when is_integer(value) and value >= 0 and value <= 0xFFFF do
    value |> Integer.to_string(16) |> String.pad_leading(4, "0")
  end

  defp hex_id(value) when is_binary(value) do
    cleaned = value |> String.trim() |> String.downcase()
    if Regex.match?(~r/^[0-9a-f]{1,4}$/, cleaned), do: String.pad_leading(cleaned, 4, "0"), else: ""
  end

  defp hex_id(_), do: ""

  defp flag(true), do: true
  defp flag(false), do: false
  defp flag("true"), do: true
  defp flag("false"), do: false
  defp flag(_), do: nil

  defp plain(value, max) when is_binary(value) do
    value
    |> String.replace(~r/[\x00-\x1F]/, "")
    |> String.trim()
    |> String.slice(0, max)
  end

  defp plain(_, _), do: ""

  defp ensure_machine(params) do
    number = text(params["machine_no"])

    cond do
      number == "" ->
        Repo.rollback("machine_no is required")

      machine = Machines.get_by_no(number) ->
        machine

      true ->
        case Machines.create_machine(%{
               machine_no: number,
               name: text(params["name"]) |> then(fn name -> if(name == "", do: number, else: name) end),
               currency: text(params["currency"]) |> then(fn code -> if(code == "", do: "GHS", else: code) end)
             }) do
          {:ok, machine} -> machine
          {:error, changeset} -> Repo.rollback(changeset)
        end
    end
  end

  defp normalize_checks(checks) when is_list(checks) and length(checks) > 400, do: :too_many

  defp normalize_checks(checks) when is_list(checks) do
    Enum.map(checks, fn check ->
      result = text(check["result"])

      %{
        lane: int(check["lane"]),
        row: int(check["row"]),
        coil: int(check["coil"]),
        result: if(result in ["turned", "stuck", "empty", "untested"], do: result, else: "untested"),
        detail: text(check["detail"])
      }
    end)
  end

  defp normalize_checks(_), do: []

  defp board("vendele"), do: "vendele"
  defp board(_), do: "unknown"

  defp machine_no(%{machine: %{machine_no: number}}), do: number
  defp machine_no(_), do: nil

  defp text(value) when is_binary(value), do: String.trim(value)
  defp text(_), do: ""

  defp int(value, default \\ 0)
  defp int(value, _) when is_integer(value), do: value

  defp int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {number, _} -> number
      :error -> default
    end
  end

  defp int(_, default), do: default
end
