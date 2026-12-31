import { Controller } from "@hotwired/stimulus"

// Shows the server that the form was opened in a browser that runs JavaScript.
export default class extends Controller {
  static targets = [ "startedAt", "startedAtCopy" ]

  connect() {
    this.startedAtCopyTarget.value = this.startedAtTarget.value
  }
}
