public class ReviewEvent {
    public final String date;
    public final PaymentEvent event;

    public ReviewEvent(String date, PaymentEvent event) {
        this.date = date;
        this.event = event;
    }
}
