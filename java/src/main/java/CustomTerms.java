public class CustomTerms {
    final int positionId;
    final String status;
    final long price;
    final String parameters;
    final String readyBy;

    public CustomTerms(int positionId, String status, long price,
                       String parameters, String readyBy) {
        this.positionId = positionId;
        this.status = status;
        this.price = price;
        this.parameters = parameters;
        this.readyBy = readyBy;
    }
}
