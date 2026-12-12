defmodule BeamPubWeb.TimelineLive do
  use BeamPubWeb, :live_view

  alias BeamPub.Social.Actor
  alias BeamPub.ActivityPub.Activities.{Announce, Create, Like}

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket) do
      Phoenix.PubSub.subscribe(BeamPub.PubSub, "directory")
    end

    {:ok,
     assign(socket,
       current_user: nil,
       actor_state: nil,
       active_tab: :inbox,
       active_users: list_active_users(),
       form_version: 0,
       info_message: nil
     )}
  end

  # Connexion verrouillée sur cette fenêtre
  @impl true
  def handle_event("join", %{"username" => raw_name}, socket) do
    username = raw_name |> String.trim() |> String.downcase()

    if username == "" do
      {:noreply, socket}
    else
      if connected?(socket) do
        Phoenix.PubSub.subscribe(BeamPub.PubSub, "timeline:#{username}")
      end

      state = Actor.get_state(username)
      users = list_active_users()
      Phoenix.PubSub.broadcast(BeamPub.PubSub, "directory", {:directory_updated, users})

      {:noreply,
       assign(socket,
         current_user: username,
         actor_state: state,
         active_users: users,
         active_tab: :inbox,
         info_message: nil
       )}
    end
  end

  # Changer d'onglet (Mon fil / Mes posts)
  @impl true
  def handle_event("switch_tab", %{"tab" => "inbox"}, socket) do
    {:noreply, assign(socket, active_tab: :inbox)}
  end

  def handle_event("switch_tab", %{"tab" => "outbox"}, socket) do
    {:noreply, assign(socket, active_tab: :outbox)}
  end

  # Publier un message
  @impl true
  def handle_event("publish", %{"content" => content}, socket) do
    author = socket.assigns.current_user
    trimmed = String.trim(content)

    if author && trimmed != "" do
      Actor.publish(author, trimmed)

      {:noreply,
       assign(socket,
         form_version: socket.assigns.form_version + 1,
         info_message: "Message publié !"
       )}
    else
      {:noreply, socket}
    end
  end

  # Suivre un autre utilisateur
  @impl true
  def handle_event("follow", %{"target" => raw_target}, socket) do
    me = socket.assigns.current_user
    target = raw_target |> String.trim() |> String.downcase()

    if me && target != "" && target != me do
      Actor.follow(me, target)

      {:noreply,
       assign(socket,
         form_version: socket.assigns.form_version + 1,
         info_message: "Demande de suivi envoyée à @#{target}"
       )}
    else
      {:noreply, socket}
    end
  end

  # Liker un post
  @impl true
  def handle_event("like", %{"id" => note_id}, socket) do
    me = socket.assigns.current_user
    state = socket.assigns.actor_state

    with true <- not is_nil(me) and not is_nil(state),
         false <- MapSet.member?(state.liked, note_id),
         %{} = note <- find_note_by_id(state, note_id) do
      Actor.like(me, note)
    end

    {:noreply, socket}
  end

  # Republier (Announce) un post à ses followers
  @impl true
  def handle_event("announce", %{"id" => note_id}, socket) do
    me = socket.assigns.current_user
    state = socket.assigns.actor_state

    with true <- not is_nil(me) and not is_nil(state),
         false <- MapSet.member?(state.announced, note_id),
         %{} = note <- find_note_by_id(state, note_id) do
      Actor.announce(me, note)

      {:noreply, assign(socket, info_message: "Post republié à tes abonnés !")}
    else
      _ -> {:noreply, socket}
    end
  end

  # Mises à jour temps réel via PubSub
  @impl true
  def handle_info({:state_updated, new_state}, socket) do
    {:noreply, assign(socket, actor_state: new_state)}
  end

  def handle_info({:inbox_updated, _new_inbox}, socket) do
    {:noreply, socket}
  end

  def handle_info({:directory_updated, users}, socket) do
    {:noreply, assign(socket, active_users: users)}
  end

  # Helpers privés
  defp find_note_by_id(state, note_id) do
    (state.inbox ++ state.outbox)
    |> Enum.find_value(fn
      %Create{object: %{id: ^note_id} = note} -> note
      %Announce{object: %{id: ^note_id} = note} -> note
      _ -> nil
    end)
  end

  defp extract_post(%Create{actor: author, object: note}) do
    {nil, author, note}
  end

  defp extract_post(%Announce{actor: booster, object: note}) do
    {booster, note.attributed_to, note}
  end

  defp likes_count(inbox, note_id) do
    Enum.count(inbox, fn
      %Like{object: %{id: ^note_id}} -> true
      _ -> false
    end)
  end

  defp initial(username) do
    username |> String.first() |> String.upcase()
  end

  defp list_active_users do
    BeamPub.ActorRegistry
    |> Horde.Registry.select([{{:"$1", :_, :_}, [], [:"$1"]}])
    |> Enum.sort()
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="min-h-screen bg-base-200 text-base-content">
      <%= if is_nil(@current_user) do %>
        <!-- ÉCRAN D'ENTRÉE -->
        <div class="flex items-center justify-center min-h-screen p-4">
          <div class="card w-full max-w-md bg-base-100 shadow-xl border border-base-300">
            <div class="card-body space-y-4">
              <div class="text-center space-y-1">
                <h1 class="text-3xl font-extrabold text-primary">Elixir-Chat</h1>
                <p class="text-sm opacity-70">
                  Entre ton pseudo pour ouvrir une session sur cette fenêtre.
                </p>
              </div>

              <form phx-submit="join" class="space-y-4">
                <label class="form-control w-full">
                  <div class="label">
                    <span class="label-text font-medium">Nom d'utilisateur</span>
                  </div>
                  <input
                    type="text"
                    name="username"
                    placeholder="ex: alice"
                    required
                    autofocus
                    class="input input-bordered w-full"
                  />
                </label>
                <button type="submit" class="btn btn-primary w-full">
                  Entrer dans Elixir-Chat
                </button>
              </form>
            </div>
          </div>
        </div>
      <% else %>
        <!-- BARRE SUPÉRIEURE -->
        <div class="navbar bg-base-100 border-b border-base-300 px-6 sticky top-0 z-10">
          <div class="flex-1 gap-3">
            <span class="text-xl font-extrabold text-primary">Elixir-Chat</span>
            <span class="badge badge-success badge-outline badge-sm">Connecté</span>
          </div>
          <div class="flex-none gap-3 items-center">
            <div class="text-right hidden sm:block">
              <p class="font-bold text-sm leading-tight">@<%= @current_user %></p>
              <p class="text-xs opacity-60">
                <%= MapSet.size(@actor_state.following) %> abonnements ·
                <%= MapSet.size(@actor_state.followers) %> abonnés
              </p>
            </div>
            <div class="avatar placeholder">
              <div class="bg-primary text-primary-content rounded-full w-10">
                <span class="font-bold"><%= initial(@current_user) %></span>
              </div>
            </div>
          </div>
        </div>

        <!-- CONTENU EN 2 COLONNES -->
        <div class="max-w-5xl mx-auto p-6 grid grid-cols-1 lg:grid-cols-3 gap-6">
          <!-- COLONNE PRINCIPALE -->
          <div class="lg:col-span-2 space-y-6">
            <div :if={@info_message} class="alert alert-success text-sm py-2">
              <span><%= @info_message %></span>
            </div>

            <!-- Carte de publication -->
            <div class="card bg-base-100 shadow-sm border border-base-300">
              <div class="card-body p-5">
                <form id={"publish-form-#{@form_version}"} phx-submit="publish" class="space-y-3">
                  <textarea
                    name="content"
                    rows="3"
                    placeholder={"Quoi de neuf, @#{@current_user} ?"}
                    class="textarea textarea-bordered w-full resize-none"
                    required
                  ></textarea>
                  <div class="flex justify-end">
                    <button type="submit" class="btn btn-primary btn-sm">
                      Publier en tant que @<%= @current_user %>
                    </button>
                  </div>
                </form>
              </div>
            </div>

            <!-- Onglets Inbox / Outbox -->
            <div role="tablist" class="tabs tabs-boxed bg-base-100 p-1 border border-base-300">
              <button
                type="button"
                role="tab"
                phx-click="switch_tab"
                phx-value-tab="inbox"
                class={["tab flex-1 font-medium", @active_tab == :inbox && "tab-active"]}
              >
                Mon fil (Inbox)
              </button>
              <button
                type="button"
                role="tab"
                phx-click="switch_tab"
                phx-value-tab="outbox"
                class={["tab flex-1 font-medium", @active_tab == :outbox && "tab-active"]}
              >
                Mes posts (Outbox)
              </button>
            </div>

            <!-- Liste des messages -->
            <% items = if @active_tab == :inbox, do: @actor_state.inbox, else: @actor_state.outbox %>
            <% posts = Enum.filter(items, &(match?(%Create{}, &1) or match?(%Announce{}, &1))) %>

            <div class="space-y-3">
              <%= if posts == [] do %>
                <div class="card bg-base-100 border border-base-300 p-8 text-center opacity-60">
                  <%= if @active_tab == :inbox do %>
                    Aucun message reçu. Suis quelqu'un dans la colonne de droite !
                  <% else %>
                    Tu n'as encore rien publié ni republié.
                  <% end %>
                </div>
              <% end %>

              <%= for activity <- posts do %>
                <% {booster, author, note} = extract_post(activity) %>
                <% is_liked = MapSet.member?(@actor_state.liked, note.id) %>
                <% is_announced = MapSet.member?(@actor_state.announced, note.id) %>
                <% received_likes = likes_count(@actor_state.inbox, note.id) %>

                <div class="card bg-base-100 shadow-sm border border-base-300">
                  <div class="card-body p-4 space-y-2">
                    <!-- Indicateur de republication si Announce -->
                    <div
                      :if={booster}
                      class="flex items-center gap-1.5 text-xs font-medium text-success"
                    >
                      <svg
                        xmlns="http://www.w3.org/2000/svg"
                        fill="none"
                        viewBox="0 0 24 24"
                        stroke-width="2"
                        stroke="currentColor"
                        class="w-3.5 h-3.5"
                      >
                        <path
                          stroke-linecap="round"
                          stroke-linejoin="round"
                          d="M19.5 12c0-1.232-.046-2.453-.138-3.662a4.006 4.006 0 0 0-3.7-3.7 48.678 48.678 0 0 0-7.324 0 4.006 4.006 0 0 0-3.7 3.7c-.017.22-.032.441-.046.662M19.5 12l3-3m-3 3-3-3m-12 3c0 1.232.046 2.453.138 3.662a4.006 4.006 0 0 0 3.7 3.7 48.656 48.656 0 0 0 7.324 0 4.006 4.006 0 0 0 3.7-3.7c.017-.22.032-.441.046-.662M4.5 12l3 3m-3-3-3 3"
                        />
                      </svg>
                      <span>@<%= booster %> a republié</span>
                    </div>

                    <div class="flex gap-3 items-start">
                      <div class="avatar placeholder shrink-0">
                        <div class="bg-neutral text-neutral-content rounded-full w-9">
                          <span class="text-xs font-bold"><%= initial(author) %></span>
                        </div>
                      </div>
                      <div class="flex-1 min-w-0">
                        <p class="font-bold text-sm text-primary">@<%= author %></p>
                        <p class="mt-1 whitespace-pre-wrap break-words"><%= note.content %></p>

                        <!-- Barre d'actions du post -->
                        <div class="mt-3 pt-2 border-t border-base-200 flex items-center gap-4">
                          <!-- Bouton Like -->
                          <button
                            type="button"
                            phx-click="like"
                            phx-value-id={note.id}
                            class={[
                              "btn btn-ghost btn-xs gap-1.5 px-2",
                              is_liked && "text-error"
                            ]}
                          >
                            <svg
                              xmlns="http://www.w3.org/2000/svg"
                              viewBox="0 0 24 24"
                              fill={if is_liked, do: "currentColor", else: "none"}
                              stroke="currentColor"
                              stroke-width="2"
                              class="w-4 h-4"
                            >
                              <path
                                stroke-linecap="round"
                                stroke-linejoin="round"
                                d="M21 8.25c0-2.485-2.099-4.5-4.688-4.5-1.935 0-3.597 1.126-4.312 2.733-.715-1.607-2.377-2.733-4.313-2.733C5.1 3.75 3 5.765 3 8.25c0 7.22 9 12 9 12s9-4.78 9-12Z"
                              />
                            </svg>
                            <span>
                              <%= if is_liked, do: "Aimé", else: "J'aime" %>
                              <%= if @active_tab == :outbox and received_likes > 0 do %>
                                (<%= received_likes %>)
                              <% end %>
                            </span>
                          </button>

                          <!-- Bouton Republier (Announce) -->
                          <button
                            type="button"
                            phx-click="announce"
                            phx-value-id={note.id}
                            class={[
                              "btn btn-ghost btn-xs gap-1.5 px-2",
                              is_announced && "text-success"
                            ]}
                          >
                            <svg
                              xmlns="http://www.w3.org/2000/svg"
                              fill="none"
                              viewBox="0 0 24 24"
                              stroke-width="2"
                              stroke="currentColor"
                              class="w-4 h-4"
                            >
                              <path
                                stroke-linecap="round"
                                stroke-linejoin="round"
                                d="M19.5 12c0-1.232-.046-2.453-.138-3.662a4.006 4.006 0 0 0-3.7-3.7 48.678 48.678 0 0 0-7.324 0 4.006 4.006 0 0 0-3.7 3.7c-.017.22-.032.441-.046.662M19.5 12l3-3m-3 3-3-3m-12 3c0 1.232.046 2.453.138 3.662a4.006 4.006 0 0 0 3.7 3.7 48.656 48.656 0 0 0 7.324 0 4.006 4.006 0 0 0 3.7-3.7c.017-.22.032-.441.046-.662M4.5 12l3 3m-3-3-3 3"
                              />
                            </svg>
                            <span>
                              <%= if is_announced, do: "Republié", else: "Republier" %>
                            </span>
                          </button>
                        </div>
                      </div>
                    </div>
                  </div>
                </div>
              <% end %>
            </div>
          </div>

          <!-- COLONNE LATÉRALE -->
          <div class="space-y-6">
            <!-- Suivre un utilisateur -->
            <div class="card bg-base-100 shadow-sm border border-base-300">
              <div class="card-body p-5 space-y-3">
                <h2 class="font-bold text-base">Suivre un compte</h2>
                <form id={"follow-form-#{@form_version}"} phx-submit="follow" class="flex gap-2">
                  <input
                    type="text"
                    name="target"
                    placeholder="ex: bob"
                    class="input input-bordered input-sm flex-1"
                    required
                  />
                  <button type="submit" class="btn btn-neutral btn-sm">Suivre</button>
                </form>
              </div>
            </div>

            <!-- Annuaire des utilisateurs actifs -->
            <div class="card bg-base-100 shadow-sm border border-base-300">
              <div class="card-body p-5 space-y-3">
                <div class="flex items-center justify-between">
                  <h2 class="font-bold text-base">Utilisateurs actifs</h2>
                  <span class="badge badge-ghost badge-sm">
                    <%= length(@active_users) %>
                  </span>
                </div>

                <% other_users = Enum.reject(@active_users, &(&1 == @current_user)) %>

                <%= if other_users == [] do %>
                  <p class="text-xs opacity-60">Aucun autre compte actif pour l'instant.</p>
                <% else %>
                  <div class="divide-y divide-base-200">
                    <div
                      :for={user <- other_users}
                      class="py-2 flex items-center justify-between gap-2"
                    >
                      <div class="flex items-center gap-2 min-w-0">
                        <span class="w-2 h-2 rounded-full bg-success shrink-0"></span>
                        <span class="text-sm font-medium truncate">@<%= user %></span>
                      </div>

                      <%= if MapSet.member?(@actor_state.following, user) do %>
                        <span class="badge badge-ghost badge-xs">Suivi</span>
                      <% else %>
                        <button
                          type="button"
                          phx-click="follow"
                          phx-value-target={user}
                          class="btn btn-xs btn-outline btn-primary"
                        >
                          Suivre
                        </button>
                      <% end %>
                    </div>
                  </div>
                <% end %>
              </div>
            </div>

            <!-- Liste des abonnements -->
            <div class="card bg-base-100 shadow-sm border border-base-300">
              <div class="card-body p-5 space-y-3">
                <div class="flex items-center justify-between">
                  <h2 class="font-bold text-base">Abonnements</h2>
                  <span class="badge badge-ghost badge-sm">
                    <%= MapSet.size(@actor_state.following) %>
                  </span>
                </div>

                <%= if MapSet.size(@actor_state.following) == 0 do %>
                  <p class="text-xs opacity-60">Tu ne suis personne pour l'instant.</p>
                <% else %>
                  <div class="flex flex-wrap gap-2">
                    <span
                      :for={user <- MapSet.to_list(@actor_state.following)}
                      class="badge badge-outline py-3"
                    >
                      @<%= user %>
                    </span>
                  </div>
                <% end %>
              </div>
            </div>

            <!-- Liste des abonnés -->
            <div class="card bg-base-100 shadow-sm border border-base-300">
              <div class="card-body p-5 space-y-3">
                <div class="flex items-center justify-between">
                  <h2 class="font-bold text-base">Abonnés</h2>
                  <span class="badge badge-ghost badge-sm">
                    <%= MapSet.size(@actor_state.followers) %>
                  </span>
                </div>

                <%= if MapSet.size(@actor_state.followers) == 0 do %>
                  <p class="text-xs opacity-60">Aucun abonné pour l'instant.</p>
                <% else %>
                  <div class="flex flex-wrap gap-2">
                    <span
                      :for={user <- MapSet.to_list(@actor_state.followers)}
                      class="badge badge-primary badge-outline py-3"
                    >
                      @<%= user %>
                    </span>
                  </div>
                <% end %>
              </div>
            </div>
          </div>
        </div>
      <% end %>
    </div>
    """
  end
end
