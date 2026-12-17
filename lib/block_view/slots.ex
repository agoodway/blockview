defmodule BlockView.Slots do
  @moduledoc """
  Trusted modules can declare slots/0 returning a map of names to :any or
  lists of permitted types, and parents/0 to restrict their own placement.
  """

  def definitions(module) do
    if exported?(module, :slots, 0),
      do: module.slots(),
      else: %{}
  end

  def enabled?(registry) do
    any_slots?(:maps.iterator(registry))
  end

  defp any_slots?(iter) do
    case :maps.next(iter) do
      :none -> false
      {_type, mod, next} -> definitions(mod) != %{} or any_slots?(next)
    end
  end

  def insertion_types(editor) do
    case BlockView.Document.parent_slot(editor.document, editor.selected_id) do
      {type, name} ->
        types(editor.registry, type, definitions(editor.registry[type])[name])

      nil ->
        types(editor.registry, nil, :any)
    end
  end

  def types(registry, parent_type, rule) do
    for {type, module} <- registry, allowed?(module, parent_type, rule, type), do: type
  end

  def allowed?(module, parent_type, rule, type) do
    (rule == :any or type in rule) and
      loaded?(module) and
      (not exported?(module, :parents, 0) or parent_type in module.parents())
  end

  defp loaded?(module) when is_atom(module) do
    :erlang.module_loaded(module) or Code.ensure_loaded?(module)
  end

  defp loaded?(_), do: false

  defp exported?(module, fun, arity) when is_atom(module) do
    :erlang.function_exported(module, fun, arity) or
      (not :erlang.module_loaded(module) and Code.ensure_loaded?(module) and
         :erlang.function_exported(module, fun, arity))
  end

  defp exported?(_, _, _), do: false
end
